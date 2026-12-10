import Foundation
import Security

/// Optionale Cloud-Anbieter mit eigenem API-Schlüssel. Standardmäßig aus – dann bleibt alles lokal.
enum CloudProvider: String, CaseIterable, Identifiable {
    case anthropic, openai, gemini, openrouter
    var id: String { rawValue }

    var label: String {
        switch self {
        case .anthropic: return "Claude (Anthropic)"
        case .openai: return "ChatGPT (OpenAI)"
        case .gemini: return "Gemini (Google)"
        case .openrouter: return "OpenRouter (viele Modelle)"
        }
    }

    var defaultModel: String {
        switch self {
        case .anthropic: return "claude-sonnet-5-5"
        case .openai: return "gpt-5-mini"
        case .gemini: return "gemini-flash-latest"
        case .openrouter: return "google/gemini-flash-latest"
        }
    }

    var keyURL: URL {
        switch self {
        case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        case .openrouter: return URL(string: "https://openrouter.ai/keys")!
        }
    }

    /// OpenAI-kompatible Endpunkte (Anthropic hat ein eigenes Format).
    var openAIBaseURL: String? {
        switch self {
        case .anthropic: return nil
        case .openai: return "https://api.openai.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .openrouter: return "https://openrouter.ai/api/v1"
        }
    }
}

struct CloudClient {
    let provider: CloudProvider
    let model: String
    let apiKey: String

    func generate(system: String, user: String, temperature: Float, maxTokens: Int) async throws -> String {
        guard !apiKey.isEmpty else { throw LLMError.server("Kein API-Schlüssel hinterlegt (Einstellungen → Schreiben).") }
        if let base = provider.openAIBaseURL {
            return try await LocalServerClient(baseURL: base, model: model, apiKey: apiKey)
                .generate(system: system, user: user, temperature: temperature)
        }
        // Anthropic Messages API
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "temperature": temperature,
            "system": system,
            "messages": [["role": "user", "content": user]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LLMError.server(String(data: data, encoding: .utf8) ?? "Fehler")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = json["content"] as? [[String: Any]] else {
            throw LLMError.server("Unerwartete Antwort")
        }
        return content.compactMap { $0["text"] as? String }.joined()
    }
}

/// API-Schlüssel liegen im macOS-Schlüsselbund, nicht in den Einstellungen.
enum Keychain {
    private static let service = "de.fluesterpost.app.apikeys"

    static func get(_ account: String) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}
