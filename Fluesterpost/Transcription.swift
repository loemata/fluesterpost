import Foundation
import FluidAudio
import WhisperKit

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
        let result = try await manager.transcribe(Self.padded(samples))
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parakeet mag sehr kurze Clips nicht – auf mindestens 1 s auffüllen.
    static func padded(_ samples: [Float]) -> [Float] {
        let minCount = Int(AudioRecorder.sampleRate)
        guard samples.count < minCount else { return samples }
        return samples + [Float](repeating: 0, count: minCount - samples.count)
    }
}

/// OpenAI Whisper Large v3 Turbo über WhisperKit (CoreML). Etwas genauer bei Deutsch, aber langsamer.
final class WhisperTranscriber: Transcriber {
    private var pipe: WhisperKit?
    private let model: String
    var isReady: Bool { pipe != nil }

    init(model: String = "large-v3-v20240930_turbo") {
        self.model = model
    }

    func prepare() async throws {
        guard pipe == nil else { return }
        pipe = try await WhisperKit(WhisperKitConfig(model: model))
    }

    func transcribe(_ samples: [Float], language: String) async throws -> String {
        try await prepare()
        guard let pipe else { return "" }
        var options = DecodingOptions()
        options.task = .transcribe
        options.language = language
        options.usePrefillPrompt = true
        options.skipSpecialTokens = true
        options.withoutTimestamps = true
        let results = try await pipe.transcribe(audioArray: ParakeetTranscriber.padded(samples), decodeOptions: options)
        return results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
