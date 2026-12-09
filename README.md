# Flüsterpost

Lokale Diktier- und Schreib-App für den Mac. Kein Abo, keine Cloud: Spracherkennung und Sprachmodell laufen komplett auf dem Gerät.

- **Diktat** (Standard: ⌥ Leertaste halten): sprechen, loslassen, Text steht in der aktiven App und in der Zwischenablage.
- **KI-Auftrag** (Standard: ⌥⇧ Leertaste halten): „Schreib eine nette Mail an Lena, dass ich den Termin nicht schaffe, der KVA für nächste Woche ist im Anhang, ich freu mich auf Rückmeldung“ → fertige Mail.
- **Mit Markierung**: Text markieren (z. B. eine Mail), KI-Taste halten, „Antworte freundlich, dass Donnerstag passt“.
- Schreibaufträge werden auch beim normalen Diktat erkannt, wenn du mit „Schreib …“, „Formulier …“ usw. anfängst.

## Bausteine

| Teil | Technik | Lizenz |
|---|---|---|
| Spracherkennung (Standard) | NVIDIA Parakeet TDT 0.6B v3 über [FluidAudio](https://github.com/FluidInference/FluidAudio), Neural Engine | Apache 2.0 / Modell CC-BY-4.0 |
| Spracherkennung (Alternative) | Whisper Large v3 Turbo über [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) | MIT |
| Sprachmodell | Qwen3 (4B / 8B / 14B / 30B-A3B) über [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) | MIT / Apache 2.0 |
| Alternative | Jeder lokale OpenAI-kompatible Server (Ollama, LM Studio) | – |
| Tastenkürzel | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) | MIT |

Die App wählt das Sprachmodell nach Arbeitsspeicher: 8 GB → 4B, 16 GB → 8B, 24 GB → 14B, ab 32 GB → 30B-A3B. Umstellen geht in den Einstellungen.

## Selbst bauen

Voraussetzungen: Mac mit Apple Silicon, **Xcode 26** (wegen Swift 6.2 in den Paketen), [Homebrew](https://brew.sh).

```bash
brew install xcodegen
cd Fluesterpost
xcodegen generate
open Fluesterpost.xcodeproj
```

In Xcode:
1. Projekt „Fluesterpost“ → Target → *Signing & Capabilities* → dein Team auswählen.
2. Beim ersten Build fragt Xcode, ob es den Makros von `mlx-swift-lm` vertrauen soll → **Trust & Enable**.
3. ⌘R. Das Symbol erscheint in der Menüleiste.

Beim ersten Start:
- Mikrofon erlauben.
- **Bedienungshilfen** erlauben (Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen → Flüsterpost). Ohne das landet der Text nur in der Zwischenablage.
- Die Modelle laden einmalig: Parakeet ca. 0,5 GB, Qwen3 8B ca. 4,6 GB. Danach läuft alles offline.

> Hinweis: Nach jedem neuen Build aus Xcode verlangt macOS die Bedienungshilfen-Freigabe manchmal erneut. Dann den alten Eintrag entfernen und neu hinzufügen.

## An andere weitergeben

Damit andere die App ohne Warnmeldung öffnen können, muss sie signiert und notarisiert sein. Dafür brauchst du das Apple Developer Program (99 $/Jahr).

1. In Xcode → Settings → Accounts ein „Developer ID Application“-Zertifikat anlegen.
2. Einmalig die Zugangsdaten für die Notarisierung speichern (App-spezifisches Passwort von appleid.apple.com):
   ```bash
   xcrun notarytool store-credentials fluesterpost --apple-id DEINE@MAIL --team-id DEINETEAMID
   ```
3. Bauen:
   ```bash
   ./scripts/release.sh
   ```
4. `build/Fluesterpost.dmg` verschicken. Empfänger ziehen die App in „Programme“, starten sie und erlauben Mikrofon und Bedienungshilfen.

Ohne Developer-Account geht es auch, dann müssen Empfänger beim ersten Öffnen *Rechtsklick → Öffnen* wählen bzw. in Datenschutz & Sicherheit „Trotzdem öffnen“ klicken.

## Gute Texte bekommen

Der größte Hebel ist nicht das Modell, sondern der Stil:
- Unter **Einstellungen → Schreiben** Namen und eine Zeile zum eigenen Schreibstil eintragen.
- Unter **Stile** pro Stil einen echten Beispieltext in deinem Ton hinterlegen.
- Mit mindestens 32 GB das Pro-Modell nehmen, auf 16 GB lohnt sich ein Test mit „Plus – Qwen3 14B“.

## Projektstruktur

```
project.yml                 XcodeGen-Spezifikation (Pakete, Info.plist, Rechte)
Fluesterpost/
  FluesterpostApp.swift     Menüleisten-App
  AppState.swift            Ablauf: Aufnahme → Erkennung → KI → Einfügen
  AudioRecorder.swift       Mikrofon, 16 kHz Mono
  Transcription.swift       Parakeet und Whisper
  LLMService.swift          MLX-Modell bzw. lokaler Server
  ModelCatalog.swift        Modellauswahl nach RAM
  WritingStyle.swift        Stile, Prompts, Text-Bereinigung
  TextOutput.swift          Zwischenablage, Einfügen, Markierung lesen
  HUD.swift                 Schwebende Statusanzeige
  SettingsView.swift        Einstellungen
scripts/release.sh          Signierte, notarisierte DMG
```

## Nächste Schritte

- Automatische Updates (Sparkle)
- iPhone-Version (Action-Taste/Kurzbefehl → Zwischenablage, danach eigene Tastatur)
- Live-Text während des Sprechens (Streaming-Erkennung)
