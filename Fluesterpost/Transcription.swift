import Foundation
import FluidAudio

protocol Transcriber: AnyObject {
    var isReady: Bool { get }
    func prepare() async throws
    func transcribe(_ samples: [Float], language: String) async throws -> String
}

/// NVIDIA Parakeet TDT 0.6B v3 über FluidAudio (CoreML, Neural Engine).
/// 25 europäische Sprachen inkl. Deutsch, extrem schnell, keine Halluzinationen bei Stille.
final class ParakeetTranscriber: Transcriber {
    private var manager: AsrManager?
    var isReady: Bool { manager != nil }

    func prepare() async throws {
        guard manager == nil else { return }
        let models = try await AsrModels.downloadAndLoad(version: .v3)
        let m = AsrManager(config: .default)
        try await m.loadModels(models)
        manager = m
    }

    func transcribe(_ samples: [Float], language: String) async throws -> String {
        try await prepare()
        guard let manager else { return "" }
        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        let result = try await manager.transcribe(Self.padded(samples), decoderState: &state)
        return result.text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
    }

    /// Parakeet mag sehr kurze Clips nicht – auf mindestens 1 s auffüllen.
    static func padded(_ samples: [Float]) -> [Float] {
        let minCount = Int(AudioRecorder.sampleRate)
        guard samples.count < minCount else { return samples }
        return samples + [Float](repeating: 0, count: minCount - samples.count)
    }
}
