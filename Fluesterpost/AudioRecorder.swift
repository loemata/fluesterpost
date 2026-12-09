import AVFoundation

enum RecorderError: LocalizedError {
    case noMicrophone
    case permissionDenied
    var errorDescription: String? {
        switch self {
        case .noMicrophone: return "Kein Mikrofon gefunden."
        case .permissionDenied: return "Kein Mikrofonzugriff – bitte in den Systemeinstellungen erlauben."
        }
    }
}

/// Nimmt vom Standard-Mikrofon auf und liefert 16 kHz Mono Float32 – das Format, das Parakeet und Whisper erwarten.
final class AudioRecorder {
    static let sampleRate: Double = 16_000

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private let lock = NSLock()
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                             sampleRate: AudioRecorder.sampleRate,
                                             channels: 1, interleaved: false)!

    /// Pegel 0…1 für die Anzeige (wird vom Audio-Thread aufgerufen).
    var onLevel: ((Float) -> Void)?

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    func start() throws {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { throw RecorderError.permissionDenied }
        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()

        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0 else { throw RecorderError.noMicrophone }
        converter = AVAudioConverter(from: inFormat, to: targetFormat)

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: inFormat) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.lock(); defer { lock.unlock() }
        return samples
    }

    private func handle(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var delivered = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if delivered {
                status.pointee = .noDataNow
                return nil
            }
            delivered = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = out.floatChannelData else { return }

        let count = Int(out.frameLength)
        let chunk = Array(UnsafeBufferPointer(start: channel[0], count: count))
        var sum: Float = 0
        for s in chunk { sum += s * s }
        let rms = count > 0 ? (sum / Float(count)).squareRoot() : 0

        lock.lock(); samples.append(contentsOf: chunk); lock.unlock()
        onLevel?(min(1, rms * 12))
    }
}
