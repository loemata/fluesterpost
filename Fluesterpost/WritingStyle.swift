import Foundation

struct WritingStyle: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    /// Wie soll der Text klingen?
    var instruction: String
    /// Optionaler Beispieltext im gewünschten Ton – der größte Hebel für gute Ergebnisse.
    var example: String = ""

    static let defaults: [WritingStyle] = [
        WritingStyle(id: "auto", name: "Automatisch",
                     instruction: "Erkenne aus dem Auftrag selbst, welche Textsorte gewünscht ist (Mail, Chatnachricht, Post, Notiz …), und triff den passenden Ton. Im Zweifel: freundlich, klar, auf den Punkt."),
        WritingStyle(id: "mail-friendly", name: "Mail – freundlich",
                     instruction: "Freundlich-professionelle E-Mail. Duzen, wenn der Auftrag es nahelegt, sonst Siezen. Kurze Absätze, warmer aber nicht schleimiger Ton, klarer nächster Schritt am Ende.",
                     example: "Hi Lena,\n\ndanke dir für das schnelle Feedback! Den Termin am Donnerstag schaffe ich leider nicht – können wir auf Freitagvormittag schieben?\n\nDen KVA für nächste Woche findest du im Anhang. Sag gern Bescheid, wenn noch etwas fehlt.\n\nViele Grüße\n[Name]"),
        WritingStyle(id: "mail-formal", name: "Mail – förmlich",
                     instruction: "Förmliche, höfliche E-Mail mit Siezen. Sachlich, präzise, keine Umgangssprache, keine Ausrufezeichen."),
        WritingStyle(id: "chat", name: "Nachricht – locker",
                     instruction: "Kurze, lockere Chatnachricht (WhatsApp/Slack). Umgangssprachlich, ohne Anrede-Floskeln und ohne Grußformel, höchstens 3 Sätze."),
        WritingStyle(id: "social", name: "Social Caption",
                     instruction: "Social-Media-Caption: starker erster Satz als Hook, kurze Zeilen, natürlich und nahbar, keine Hashtag-Flut (maximal 3 passende), keine abgedroschenen Werbefloskeln."),
        WritingStyle(id: "prompt", name: "Prompt für KI",
                     instruction: "Forme das Gesagte in einen klaren, gut strukturierten Prompt für einen KI-Assistenten um: Ziel, Kontext, Anforderungen, gewünschtes Format. Nichts erfinden, nur ordnen und präzisieren."),
        WritingStyle(id: "clean", name: "Nur glätten",
                     instruction: "Gib den diktierten Text sauber zurück: Rechtschreibung, Zeichensetzung, Füllwörter und Selbstkorrekturen bereinigen. Inhalt, Wortwahl und Ton nicht verändern."),
    ]
}

enum PromptBuilder {
    @MainActor
    static func systemPrompt(style: WritingStyle, settings: SettingsStore) -> String {
        var p = """
        Du bist ein exzellenter Ghostwriter. Der Nutzer diktiert dir per Sprache einen Auftrag; das Diktat kann Erkennungsfehler, Füllwörter und Selbstkorrekturen enthalten – verstehe, was gemeint ist.

        Regeln:
        - Gib AUSSCHLIESSLICH den fertigen Text aus. Keine Einleitung wie "Hier ist …", keine Erklärung, keine Anführungszeichen drumherum, kein Markdown.
        - Schreibe in der Sprache des Auftrags (meist Deutsch), außer es wird eine andere verlangt.
        - Klinge wie ein Mensch: natürliche, idiomatische Sätze, aktive Formulierungen. Vermeide Floskeln wie "Ich hoffe, diese Nachricht erreicht dich gut" oder "Zögern Sie nicht".
        - Übernimm alle Fakten aus dem Auftrag (Namen, Termine, Anhänge, Bitten). Erfinde keine neuen Fakten. Fehlt etwas Wichtiges, setze einen Platzhalter in eckigen Klammern, z. B. [Datum].
        - Wird ein Anhang erwähnt ("ist da drin", "anbei"), formuliere es als "im Anhang findest du …".
        - Bei E-Mails: Wenn sinnvoll, erste Zeile "Betreff: …", dann eine Leerzeile, dann die Mail.

        Stil: \(style.instruction)
        """
        if !style.example.isEmpty {
            p += "\n\nBeispiel für den gewünschten Ton (Inhalt nicht übernehmen, nur den Stil):\n---\n\(style.example)\n---"
        }
        let name = settings.userName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty {
            p += "\n\nDer Nutzer heißt \(name). Unterschreibe Mails mit diesem Namen statt mit [Name]."
        }
        let about = settings.aboutMe.trimmingCharacters(in: .whitespacesAndNewlines)
        if !about.isEmpty {
            p += "\n\nÜber den Nutzer und seinen Schreibstil:\n\(about)"
        }
        return p
    }

    static func userPrompt(request: String, context: String?) -> String {
        guard let context, !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Auftrag (diktiert):\n\(request)"
        }
        return """
        Markierter Text (Kontext, z. B. eine Mail, auf die geantwortet werden soll, oder ein Text, der überarbeitet werden soll):
        ---
        \(context)
        ---

        Auftrag (diktiert):
        \(request)
        """
    }

    static let polishSystem = """
    Du bereinigst diktierten Text. Korrigiere Rechtschreibung und Zeichensetzung, entferne Füllwörter (äh, ähm, also halt) und löse Selbstkorrekturen auf ("am Montag, nein, Dienstag" → "am Dienstag"). Ändere sonst nichts an Inhalt, Wortwahl oder Ton. Gib nur den bereinigten Text aus.
    """
}

enum TextCleanup {
    /// Entfernt <think>…</think>-Blöcke (Qwen3) und typische Vorreden.
    static func finalize(_ raw: String) -> String {
        var s = raw
        while let start = s.range(of: "<think>"), let end = s.range(of: "</think>", range: start.upperBound..<s.endIndex) {
            s.removeSubrange(start.lowerBound..<end.upperBound)
        }
        s = s.replacingOccurrences(of: "</think>", with: "")
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let preambles = ["Hier ist", "Hier ist die", "Hier ist der", "Hier ist eine", "Gerne!", "Gern!"]
        if let firstLine = s.split(separator: "\n", maxSplits: 1).first,
           preambles.contains(where: { firstLine.hasPrefix($0) }),
           firstLine.hasSuffix(":") {
            s = String(s.dropFirst(firstLine.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if s.count > 2, s.first == "\"", s.last == "\"" { s = String(s.dropFirst().dropLast()) }
        return s
    }

    static func removeFillers(_ text: String) -> String {
        let pattern = #"(?i)(?<![\p{L}])(äh+m*|ähm+|öh+m*|hm+)(?![\p{L}])[,]?\s*"#
        let cleaned = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        return cleaned.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func applyVocabulary(_ text: String, pairs: [(String, String)]) -> String {
        var s = text
        for (wrong, right) in pairs {
            let escaped = NSRegularExpression.escapedPattern(for: wrong)
            s = s.replacingOccurrences(of: "(?i)(?<![\\p{L}])\(escaped)(?![\\p{L}])", with: right, options: .regularExpression)
        }
        return s
    }
}

enum IntentDetector {
    /// Startet das Diktat mit einem Schreibauftrag? Dann geht es automatisch an die KI.
    static func isInstruction(_ text: String) -> Bool {
        let t = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let starters = ["schreib", "schreibe", "formulier", "formuliere", "verfasse", "verfass", "entwirf", "entwerfe",
                        "mach daraus", "mach mir", "erstelle", "erstell", "übersetze", "übersetz", "antworte", "antwort auf",
                        "fasse", "fass zusammen", "kürze", "kürz", "überarbeite", "überarbeit", "write", "draft", "translate", "reply"]
        return starters.contains { t.hasPrefix($0 + " ") || t == $0 }
    }
}
