import SwiftUI
import AVFoundation

@main
struct FluesterpostApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        Window("Flüsterpost", id: "status") {
            StatusView()
                .environmentObject(state)
                .environmentObject(state.settings)
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuContent()
                .environmentObject(state)
                .environmentObject(state.settings)
        } label: {
            Image(systemName: state.menuIcon)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(state)
                .environmentObject(state.settings)
        }
    }
}

struct MenuContent: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Flüsterpost").font(.headline)
                Spacer()
                Text(state.statusText).font(.caption).foregroundStyle(.secondary)
            }

            if !state.setupHints.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.setupHints, id: \.self) { hint in
                        Label(hint, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Divider()

            Text("Diktat: \(settings.dictateShortcutLabel)   ·   KI-Auftrag: \(settings.aiShortcutLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Stil", selection: $settings.selectedStyleID) {
                ForEach(settings.styles) { style in
                    Text(style.name).tag(style.id)
                }
            }

            if !state.history.isEmpty {
                Divider()
                Text("Zuletzt").font(.caption).foregroundStyle(.secondary)
                ForEach(state.history.prefix(5), id: \.self) { entry in
                    Button {
                        TextOutput.copy(entry)
                    } label: {
                        Text(entry)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .help("Klicken zum Kopieren")
                }
            }

            Divider()

            HStack {
                SettingsLink { Text("Einstellungen …") }
                Spacer()
                Button("Beenden") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 340)
    }
}

/// Startfenster: zeigt, ob alles bereit ist – damit man nach dem Öffnen sofort etwas sieht.
struct StatusView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "waveform").font(.system(size: 28)).foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text("Flüsterpost").font(.title2.bold())
                    Text(state.statusText).foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                row(state.speechReady, "Spracherkennung")
                row(state.llmReady || settings.llmBackend != .builtIn, settings.llmBackend == .builtIn ? "LLM für KI-Aufträge (lokal)" : "LLM für KI-Aufträge (\(settings.llmBackend == .cloud ? settings.cloudProvider.label : "lokaler Server"))")
                row(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, "Mikrofon erlaubt")
                row(TextOutput.hasAccessibility, "Bedienungshilfen erlaubt (zum Einfügen)")
            }

            if !state.isLoading && (!state.speechReady || (!state.llmReady && settings.llmBackend == .builtIn)) {
                Button("Modelle laden / erneut versuchen") { Task { await state.startup() } }
                    .buttonStyle(.borderedProminent)
            }

            if !state.llmReady && state.llmProgress > 0 && settings.llmBackend == .builtIn {
                ProgressView(value: state.llmProgress) {
                    Text("LLM wird geladen: \(Int(state.llmProgress * 100)) %").font(.caption)
                }
            } else if case .loading = state.phase {
                ProgressView().progressViewStyle(.linear)
                Text("Beim ersten Start werden die Modelle geladen (einige GB). Das kann ein paar Minuten dauern.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Divider()
            Text("**\(settings.dictateShortcutLabel)** halten → diktieren\n**\(settings.aiShortcutLabel)** halten → KI-Auftrag („Schreib eine Mail an …“)")
                .font(.callout)

            HStack {
                if !TextOutput.hasAccessibility {
                    Button("Bedienungshilfen öffnen") { TextOutput.openAccessibilitySettings() }
                }
                Spacer()
                SettingsLink { Text("Einstellungen …") }
            }
            Text("Du kannst dieses Fenster schließen – Flüsterpost läuft in der Menüleiste weiter.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 420)
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in state.refreshSetupHints() }
    }

    private func row(_ ok: Bool, _ text: String) -> some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "circle.dotted")
            .foregroundStyle(ok ? .green : .secondary)
    }
}
