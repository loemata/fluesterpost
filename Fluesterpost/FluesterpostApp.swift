import SwiftUI

@main
struct FluesterpostApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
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
