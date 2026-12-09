import Foundation

struct LLMChoice: Identifiable, Hashable {
    let id: String          // Hugging-Face-ID (mlx-community)
    let name: String
    let downloadGB: Double
    let minRAMGB: Int
    let note: String
}

enum ModelCatalog {
    /// Alle Modelle nutzen Architekturen, die mlx-swift-lm sicher unterstützt (qwen3 / qwen3_moe).
    /// Eigene IDs (z. B. neuere Gemma-Modelle) können in den Einstellungen eingetragen werden.
    static let all: [LLMChoice] = [
        LLMChoice(id: "mlx-community/Qwen3-4B-Instruct-2507-4bit",
                  name: "Kompakt – Qwen3 4B", downloadGB: 2.3, minRAMGB: 8,
                  note: "Für 8-GB-Macs. Kurze Mails und Nachrichten."),
        LLMChoice(id: "mlx-community/Qwen3-8B-4bit",
                  name: "Standard – Qwen3 8B", downloadGB: 4.6, minRAMGB: 16,
                  note: "Guter Allrounder für 16 GB."),
        LLMChoice(id: "mlx-community/Qwen3-14B-4bit",
                  name: "Plus – Qwen3 14B", downloadGB: 8.3, minRAMGB: 24,
                  note: "Bessere Texte, auf 16 GB möglich aber langsamer und knapp."),
        LLMChoice(id: "mlx-community/Qwen3-30B-A3B-Instruct-2507-4bit",
                  name: "Pro – Qwen3 30B-A3B", downloadGB: 17.2, minRAMGB: 32,
                  note: "Beste Qualität und trotzdem schnell. Ab 32 GB."),
    ]

    static var ramGB: Int {
        Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded())
    }

    /// Standard beim ersten Start: höchstens das 8B-Modell (4,6 GB), damit der erste Download schnell klappt.
    /// Größere Modelle lassen sich in den Einstellungen wählen.
    static func recommended(ram: Int = ramGB) -> LLMChoice {
        let fitting = all.filter { $0.minRAMGB <= ram && $0.downloadGB <= 5 }
        return fitting.last ?? all[0]
    }

    static func best(ram: Int = ramGB) -> LLMChoice {
        all.last { $0.minRAMGB <= ram } ?? all[0]
    }

    static func choice(for id: String) -> LLMChoice? { all.first { $0.id == id } }
}
