import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Halten = Diktat. Loslassen = Text wird eingefügt.
    static let dictate = Self("dictate", default: .init(.space, modifiers: [.option]))
    /// Halten = KI-Auftrag ("Schreib eine Mail an …"). Loslassen = fertiger Text.
    static let aiTask = Self("aiTask", default: .init(.space, modifiers: [.option, .shift]))
}

enum SpeechEngine: String, CaseIterable, Identifiable {
    case parakeet
    var id: String { rawValue }
    var label: String { "Parakeet v3 (NVIDIA) – schnell und genau" }
}

enum LLMBackend: String, CaseIterable, Identifiable {
    case builtIn
    case localServer
    case cloud
    var id: String { rawValue }
    var label: String {
        switch self {
        case .builtIn: return "Eingebaut (MLX, nichts zu installieren)"
        case .localServer: return "Lokaler Server (Ollama / LM Studio)"
        case .cloud: return "Cloud mit eigenem API-Schlüssel"
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private let d = UserDefaults.standard

    @Published var speechEngine: SpeechEngine { didSet { d.set(speechEngine.rawValue, forKey: "speechEngine") } }
    @Published var language: String { didSet { d.set(language, forKey: "language") } }
    @Published var autoPaste: Bool { didSet { d.set(autoPaste, forKey: "autoPaste") } }
    @Published var autoDetectInstructions: Bool { didSet { d.set(autoDetectInstructions, forKey: "autoDetect") } }
    @Published var useSelectionAsContext: Bool { didSet { d.set(useSelectionAsContext, forKey: "useSelection") } }
    @Published var polishDictation: Bool { didSet { d.set(polishDictation, forKey: "polishDictation") } }
    @Published var keepModelLoaded: Bool { didSet { d.set(keepModelLoaded, forKey: "keepModelLoaded") } }

    @Published var llmBackend: LLMBackend { didSet { d.set(llmBackend.rawValue, forKey: "llmBackend") } }
    @Published var llmModelID: String { didSet { d.set(llmModelID, forKey: "llmModelID") } }
    @Published var serverURL: String { didSet { d.set(serverURL, forKey: "serverURL") } }
    @Published var serverModel: String { didSet { d.set(serverModel, forKey: "serverModel") } }
    @Published var cloudProvider: CloudProvider { didSet { d.set(cloudProvider.rawValue, forKey: "cloudProvider"); cloudModel = d.string(forKey: "cloudModel-\(cloudProvider.rawValue)") ?? cloudProvider.defaultModel } }
    @Published var cloudModel: String { didSet { d.set(cloudModel, forKey: "cloudModel-\(cloudProvider.rawValue)") } }

    @Published var userName: String { didSet { d.set(userName, forKey: "userName") } }
    @Published var aboutMe: String { didSet { d.set(aboutMe, forKey: "aboutMe") } }
    @Published var vocabulary: String { didSet { d.set(vocabulary, forKey: "vocabulary") } }

    @Published var styles: [WritingStyle] { didSet { saveStyles() } }
    @Published var selectedStyleID: String { didSet { d.set(selectedStyleID, forKey: "selectedStyleID") } }

    private init() {
        speechEngine = SpeechEngine(rawValue: d.string(forKey: "speechEngine") ?? "") ?? .parakeet
        language = d.string(forKey: "language") ?? "de"
        autoPaste = d.object(forKey: "autoPaste") as? Bool ?? true
        autoDetectInstructions = d.object(forKey: "autoDetect") as? Bool ?? true
        useSelectionAsContext = d.object(forKey: "useSelection") as? Bool ?? true
        polishDictation = d.object(forKey: "polishDictation") as? Bool ?? false
        keepModelLoaded = d.object(forKey: "keepModelLoaded") as? Bool ?? true

        llmBackend = LLMBackend(rawValue: d.string(forKey: "llmBackend") ?? "") ?? .builtIn
        if d.integer(forKey: "modelDefaultsVersion") < 2 {
            d.removeObject(forKey: "llmModelID")      // einmalig auf das kleinere Startmodell zurücksetzen
            d.set(2, forKey: "modelDefaultsVersion")
        }
        llmModelID = d.string(forKey: "llmModelID") ?? ModelCatalog.recommended().id
        serverURL = d.string(forKey: "serverURL") ?? "http://localhost:11434/v1"
        serverModel = d.string(forKey: "serverModel") ?? "gemma3:12b"
        let provider = CloudProvider(rawValue: d.string(forKey: "cloudProvider") ?? "") ?? .anthropic
        cloudProvider = provider
        cloudModel = d.string(forKey: "cloudModel-\(provider.rawValue)") ?? provider.defaultModel

        userName = d.string(forKey: "userName") ?? ""
        aboutMe = d.string(forKey: "aboutMe") ?? ""
        vocabulary = d.string(forKey: "vocabulary") ?? "Kay Wau A => KVA\nKlaude => Claude"

        if let data = d.data(forKey: "styles"),
           let decoded = try? JSONDecoder().decode([WritingStyle].self, from: data),
           !decoded.isEmpty {
            styles = decoded
        } else {
            styles = WritingStyle.defaults
        }
        selectedStyleID = d.string(forKey: "selectedStyleID") ?? WritingStyle.defaults[0].id
    }

    private func saveStyles() {
        if let data = try? JSONEncoder().encode(styles) { d.set(data, forKey: "styles") }
    }

    func resetStyles() { styles = WritingStyle.defaults; selectedStyleID = styles[0].id }

    var currentStyle: WritingStyle {
        styles.first { $0.id == selectedStyleID } ?? styles.first ?? WritingStyle.defaults[0]
    }

    /// "falsch => richtig" pro Zeile
    var vocabularyPairs: [(String, String)] {
        vocabulary.split(separator: "\n").compactMap { line in
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { return nil }
            let a = parts[0].trimmingCharacters(in: .whitespaces)
            let b = parts[1].trimmingCharacters(in: .whitespaces)
            return a.isEmpty ? nil : (a, b)
        }
    }

    var dictateShortcutLabel: String { KeyboardShortcuts.getShortcut(for: .dictate)?.description ?? "–" }
    var aiShortcutLabel: String { KeyboardShortcuts.getShortcut(for: .aiTask)?.description ?? "–" }
}
