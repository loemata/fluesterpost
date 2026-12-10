import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralTab().tabItem { Label("Allgemein", systemImage: "gearshape") }
            SpeechTab().tabItem { Label("Spracherkennung", systemImage: "waveform") }
            WritingTab().tabItem { Label("Schreiben", systemImage: "sparkles") }
            StylesTab().tabItem { Label("Stile", systemImage: "text.quote") }
            VocabularyTab().tabItem { Label("Wörterbuch", systemImage: "character.book.closed") }
        }
        .frame(width: 560, height: 520)
    }
}

// MARK: - Allgemein

struct GeneralTab: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Tastenkürzel (gedrückt halten, sprechen, loslassen)") {
                KeyboardShortcuts.Recorder("Diktat:", name: .dictate)
                KeyboardShortcuts.Recorder("KI-Auftrag:", name: .aiTask)
                Text("Diktat schreibt einfach mit. KI-Auftrag macht aus „Schreib eine nette Mail an Lena, dass ich den Termin nicht schaffe …“ den fertigen Text.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Verhalten") {
                Toggle("Text automatisch in die aktive App einfügen", isOn: $settings.autoPaste)
                Toggle("Schreibaufträge auch beim normalen Diktat erkennen („Schreib …“, „Formulier …“)", isOn: $settings.autoDetectInstructions)
                Toggle("Markierten Text als Kontext nutzen (z. B. Mail markieren → „Antworte freundlich, dass …“)", isOn: $settings.useSelectionAsContext)
                Text("Das Ergebnis liegt immer auch in der Zwischenablage.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Berechtigungen") {
                HStack {
                    Label("Mikrofon", systemImage: "mic")
                    Spacer()
                    Button("Öffnen") { TextOutput.openMicrophoneSettings() }
                }
                HStack {
                    Label(TextOutput.hasAccessibility ? "Bedienungshilfen: erlaubt" : "Bedienungshilfen: fehlt (für Einfügen & Markierung)",
                          systemImage: TextOutput.hasAccessibility ? "checkmark.circle" : "exclamationmark.triangle")
                    Spacer()
                    Button("Öffnen") { TextOutput.openAccessibilitySettings() }
                }
                Button("Status aktualisieren") { state.refreshSetupHints() }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Spracherkennung

struct SpeechTab: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Modell (läuft komplett auf dem Mac)") {
                Picker("Engine", selection: $settings.speechEngine) {
                    ForEach(SpeechEngine.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: settings.speechEngine) { _, _ in state.reloadSpeechEngine() }
                Text("Parakeet v3 erkennt 25 europäische Sprachen (inkl. Deutsch und Kroatisch) automatisch, antwortet praktisch sofort und erfindet bei Stille nichts. Lädt sich beim ersten Start einmalig herunter (ca. 0,5 GB).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Nachbearbeitung") {
                Toggle("Normales Diktat zusätzlich mit dem Sprachmodell glätten (langsamer)", isOn: $settings.polishDictation)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Schreiben

struct WritingTab: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Sprachmodell") {
                Picker("Quelle", selection: $settings.llmBackend) {
                    ForEach(LLMBackend.allCases) { Text($0.label).tag($0) }
                }
                .onChange(of: settings.llmBackend) { _, _ in state.reloadLLM() }

                if settings.llmBackend == .builtIn {
                    Picker("Modell", selection: $settings.llmModelID) {
                        ForEach(ModelCatalog.all) { model in
                            Text("\(model.name) · \(String(format: "%.1f", model.downloadGB)) GB\(model.id == ModelCatalog.best().id ? " · beste Qualität für deinen Mac" : "")")
                                .tag(model.id)
                        }
                        if ModelCatalog.choice(for: settings.llmModelID) == nil {
                            Text("Eigenes: \(settings.llmModelID)").tag(settings.llmModelID)
                        }
                    }
                    .onChange(of: settings.llmModelID) { _, _ in state.reloadLLM() }
                    if let choice = ModelCatalog.choice(for: settings.llmModelID) {
                        Text("\(choice.note) Dein Mac hat \(ModelCatalog.ramGB) GB.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    CustomModelField()
                    Toggle("Modell im Speicher halten (schnellere Antworten)", isOn: $settings.keepModelLoaded)
                        .onChange(of: settings.keepModelLoaded) { _, _ in state.reloadLLM() }
                    if !state.llmReady && state.llmProgress > 0 {
                        ProgressView(value: state.llmProgress) { Text("Lädt: \(Int(state.llmProgress * 100)) %").font(.caption) }
                    } else if state.llmReady {
                        Label("Geladen und bereit", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
                    }
                } else if settings.llmBackend == .cloud {
                    CloudSettings()
                } else {
                    TextField("Server-Adresse", text: $settings.serverURL)
                    TextField("Modellname", text: $settings.serverModel)
                    Text("Ollama: http://localhost:11434/v1 · LM Studio: http://localhost:1234/v1. Damit lassen sich auch Modelle nutzen, die noch nicht eingebaut sind (z. B. Gemma).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Über dich") {
                TextField("Dein Name (für Grußformeln)", text: $settings.userName)
                VStack(alignment: .leading) {
                    Text("Wie schreibst du? (optional)").font(.caption)
                    TextEditor(text: $settings.aboutMe)
                        .font(.body)
                        .frame(height: 80)
                    Text("Beispiel: „Ich arbeite als Texter in einer Agentur, duze die meisten Kunden, schreibe kurz und direkt, ohne Floskeln.“")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct CloudSettings: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var key = ""

    var body: some View {
        Picker("Anbieter", selection: $settings.cloudProvider) {
            ForEach(CloudProvider.allCases) { Text($0.label).tag($0) }
        }
        TextField("Modell", text: $settings.cloudModel)
        HStack {
            SecureField("API-Schlüssel", text: $key)
                .onSubmit { Keychain.set(key, for: settings.cloudProvider.rawValue) }
            Button("Speichern") { Keychain.set(key, for: settings.cloudProvider.rawValue) }
        }
        HStack {
            Link("API-Schlüssel besorgen", destination: settings.cloudProvider.keyURL)
            Spacer()
            Text(Keychain.get(settings.cloudProvider.rawValue).isEmpty ? "kein Schlüssel gespeichert" : "Schlüssel gespeichert ✓")
                .font(.caption).foregroundStyle(.secondary)
        }
        Text("Achtung: In diesem Modus gehen deine diktierten Aufträge an den Anbieter. Die Spracherkennung bleibt lokal. Abgerechnet wird pro Nutzung beim Anbieter, kein Abo.")
            .font(.caption).foregroundStyle(.secondary)
            .onAppear { key = Keychain.get(settings.cloudProvider.rawValue) }
            .onChange(of: settings.cloudProvider) { _, p in key = Keychain.get(p.rawValue) }
    }
}

struct CustomModelField: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var state: AppState
    @State private var draft = ""

    var body: some View {
        HStack {
            TextField("Eigene Hugging-Face-ID (mlx-community/…)", text: $draft)
            Button("Übernehmen") {
                let id = draft.trimmingCharacters(in: .whitespaces)
                guard !id.isEmpty else { return }
                settings.llmModelID = id
                draft = ""
            }
        }
    }
}

// MARK: - Stile

struct StylesTab: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var selection: String?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(settings.styles) { style in
                        Text(style.name).tag(style.id)
                    }
                }
                HStack {
                    Button {
                        let new = WritingStyle(name: "Neuer Stil", instruction: "Beschreibe hier den Ton …")
                        settings.styles.append(new)
                        selection = new.id
                    } label: { Image(systemName: "plus") }
                    Button {
                        guard let selection, settings.styles.count > 1 else { return }
                        settings.styles.removeAll { $0.id == selection }
                        self.selection = settings.styles.first?.id
                    } label: { Image(systemName: "minus") }
                    Spacer()
                    Button("Zurücksetzen") { settings.resetStyles() }
                }
                .padding(8)
            }
            .frame(minWidth: 170, maxWidth: 200)

            if let index = settings.styles.firstIndex(where: { $0.id == selection }) {
                Form {
                    TextField("Name", text: $settings.styles[index].name)
                    VStack(alignment: .leading) {
                        Text("Ton & Regeln").font(.caption)
                        TextEditor(text: $settings.styles[index].instruction).frame(height: 110)
                    }
                    VStack(alignment: .leading) {
                        Text("Beispieltext in deinem Ton (wichtigster Hebel für gute Ergebnisse)").font(.caption)
                        TextEditor(text: $settings.styles[index].example).frame(height: 150)
                    }
                }
                .formStyle(.grouped)
            } else {
                Text("Stil auswählen").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { selection = selection ?? settings.styles.first?.id }
    }
}

// MARK: - Wörterbuch

struct VocabularyTab: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Ersetzungen – eine pro Zeile: falsch => richtig") {
                TextEditor(text: $settings.vocabulary)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 300)
                Text("Für Namen, Marken und Fachbegriffe, die die Erkennung falsch schreibt, z. B. „Rügen Walder => Rügenwalder“.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
