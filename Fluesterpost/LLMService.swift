import Foundation
import MLXLLM
import MLXLMCommon
import MLXHuggingFace
import HuggingFace
import Tokenizers

enum LLMError: LocalizedError {
    case server(String)
    case empty
    var errorDescription: String? {
        switch self {
        case .server(let msg): return "Lokaler Server: \(msg)"
        case .empty: return "Das Modell hat keinen Text geliefert."
        }
    }
}

/// Läuft komplett auf dem Mac: lädt ein MLX-Modell von Hugging Face (einmalig) und hält es im Speicher.
actor MLXEngine {
    private var container: ModelContainer?
    private var loadedID: String?

    var isLoaded: Bool { container != nil }

    private var loadingTask: Task<ModelContainer, Error>?
    private var loadingID: String?

    func load(id: String, progress: (@Sendable (Double) -> Void)? = nil) async throws {
        if loadedID == id, container != nil { return }
        // Läuft der Download für dieses Modell schon, darauf warten statt neu zu starten.
        if loadingID == id, let task = loadingTask {
            container = try await task.value
            loadedID = id
            return
        }
        container = nil
        loadedID = nil
        let configuration = ModelConfiguration(id: id)
        let task = Task {
            try await #huggingFaceLoadModelContainer(configuration: configuration, progressHandler: { p in
                progress?(p.fractionCompleted)
            })
        }
        loadingTask = task
        loadingID = id
        defer { if loadingID == id { loadingTask = nil; loadingID = nil } }
        container = try await task.value
        loadedID = id
    }

    func unload() {
        loadingTask?.cancel()
        loadingTask = nil
        loadingID = nil
        container = nil
        loadedID = nil
    }

    func generate(id: String, system: String, user: String, temperature: Float, maxTokens: Int) async throws -> String {
        try await load(id: id)
        guard let container else { throw LLMError.empty }
        var params = GenerateParameters()
        params.temperature = temperature
        params.maxTokens = maxTokens
        // enable_thinking=false schaltet bei Qwen3 das lange "Nachdenken" ab → deutlich schneller.
        let session = ChatSession(container,
                                  instructions: system,
                                  generateParameters: params,
                                  additionalContext: ["enable_thinking": false])
        return try await session.respond(to: user)
    }
}

/// Alternative: jeder OpenAI-kompatible Server auf dem eigenen Rechner (Ollama, LM Studio, llama.cpp).
struct LocalServerClient {
    let baseURL: String
    let model: String
    var apiKey: String = ""

    func generate(system: String, user: String, temperature: Float) async throws -> String {
        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions") else {
            throw LLMError.server("Ungültige Adresse")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let body: [String: Any] = [
            "model": model,
            "temperature": temperature,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LLMError.server(String(data: data, encoding: .utf8) ?? "Fehler")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw LLMError.server("Unerwartete Antwort")
        }
        return content
    }
}

@MainActor
final class LLMService {
    private let engine = MLXEngine()
    private let settings: SettingsStore

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func preload(progress: (@Sendable (Double) -> Void)? = nil) async throws {
        guard settings.llmBackend == .builtIn else { return }
        try await engine.load(id: settings.llmModelID, progress: progress)
    }

    func unload() async { await engine.unload() }

    var isLoaded: Bool { get async { await engine.isLoaded } }

    /// KI-Auftrag: "Schreib eine nette Mail an …"
    func write(request: String, context: String?) async throws -> String {
        let system = PromptBuilder.systemPrompt(style: settings.currentStyle, settings: settings)
        let user = PromptBuilder.userPrompt(request: request, context: context)
        return try await run(system: system, user: user, temperature: 0.7, maxTokens: 1200)
    }

    /// Diktat nur glätten (Füllwörter, Satzzeichen).
    func polish(_ text: String) async throws -> String {
        try await run(system: PromptBuilder.polishSystem, user: text, temperature: 0.2, maxTokens: 1200)
    }

    private func run(system: String, user: String, temperature: Float, maxTokens: Int) async throws -> String {
        let raw: String
        switch settings.llmBackend {
        case .builtIn:
            raw = try await engine.generate(id: settings.llmModelID, system: system, user: user,
                                            temperature: temperature, maxTokens: maxTokens)
        case .localServer:
            raw = try await LocalServerClient(baseURL: settings.serverURL, model: settings.serverModel)
                .generate(system: system, user: user, temperature: temperature)
        case .cloud:
            raw = try await CloudClient(provider: settings.cloudProvider, model: settings.cloudModel,
                                        apiKey: Keychain.get(settings.cloudProvider.rawValue))
                .generate(system: system, user: user, temperature: temperature, maxTokens: maxTokens)
        }
        let text = TextCleanup.finalize(raw)
        guard !text.isEmpty else { throw LLMError.empty }
        return text
    }
}
