import SwiftUI
import AVFoundation
import KeyboardShortcuts

@MainActor
final class AppState: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading(String)
        case recording(ai: Bool)
        case transcribing
        case writing
        case done
        case error(String)
    }

    @Published var phase: Phase = .idle {
        didSet { Log.info("Status: \(statusText)") }
    }
    @Published var speechReady = false
    @Published var llmReady = false
    @Published var llmProgress: Double = 0
    private var lastLoggedPercent = -10
    @Published var level: Float = 0
    @Published var history: [String] = []
    @Published var setupHints: [String] = []

    let settings = SettingsStore.shared
    private let recorder = AudioRecorder()
    private lazy var llm = LLMService(settings: settings)
    private let parakeet = ParakeetTranscriber()
    private var hud: HUDController?
    private var selectionTask: Task<String?, Never>?
    private var resetTask: Task<Void, Never>?

    init() {
        hud = HUDController(state: self)
        recorder.onLevel = { [weak self] value in
            Task { @MainActor in self?.level = value }
        }
        KeyboardShortcuts.onKeyDown(for: .dictate) { [weak self] in self?.begin(ai: false) }
        KeyboardShortcuts.onKeyUp(for: .dictate) { [weak self] in self?.finish() }
        KeyboardShortcuts.onKeyDown(for: .aiTask) { [weak self] in self?.begin(ai: true) }
        KeyboardShortcuts.onKeyUp(for: .aiTask) { [weak self] in self?.finish() }

        Task { await startup() }
    }

    // MARK: - Status

    var menuIcon: String {
        switch phase {
        case .recording: return "waveform.circle.fill"
        case .transcribing, .writing, .loading: return "ellipsis.circle"
        case .error: return "exclamationmark.bubble"
        default: return "waveform"
        }
    }

    var statusText: String {
        switch phase {
        case .idle, .done: return "Bereit"
        case .loading(let what): return what
        case .recording(let ai): return ai ? "Höre zu (KI) …" : "Höre zu …"
        case .transcribing: return "Erkenne Sprache …"
        case .writing: return "Schreibe …"
        case .error(let msg): return msg
        }
    }

    private var transcriber: Transcriber { parakeet }

    // MARK: - Start

    func startup() async {
        Log.info("Flüsterpost startet (RAM: \(ModelCatalog.ramGB) GB, Modell: \(settings.llmModelID))")
        _ = await AudioRecorder.requestPermission()
        refreshSetupHints()
        if !TextOutput.hasAccessibility { TextOutput.requestAccessibility() }

        if BundledModels.available {
            phase = .loading("Richte mitgelieferte Modelle ein …")
            await BundledModels.installIfNeeded()
        }
        phase = .loading("Lade Spracherkennung (einmalig ca. 0,5 GB) …")
        do {
            try await retrying("Spracherkennung") { try await self.transcriber.prepare() }
            speechReady = true
        } catch { show(error: "Spracherkennung: \(error.localizedDescription)"); return }

        if settings.keepModelLoaded && settings.llmBackend == .builtIn {
            phase = .loading("Lade Sprachmodell (einmalig ein paar GB) …")
            do {
                lastLLMConfig = "\(settings.llmBackend.rawValue)|\(settings.llmModelID)|\(settings.keepModelLoaded)"
                try await retrying("Sprachmodell") { try await self.llm.preload(progress: self.progressReporter()) }
                llmReady = true
            } catch { show(error: "Sprachmodell: \(error.localizedDescription)"); return }
        }
        phase = .idle
    }

    func refreshSetupHints() {
        var hints: [String] = []
        if AVCaptureDeviceAuthorized() == false { hints.append("Mikrofonzugriff fehlt (Einstellungen → Allgemein)") }
        if !TextOutput.hasAccessibility { hints.append("Bedienungshilfen fehlen – Text wird nur kopiert") }
        setupHints = hints
    }

    func reloadSpeechEngine() {
        Task {
            phase = .loading("Lade Spracherkennung …")
            do { try await transcriber.prepare(); phase = .idle } catch { show(error: error.localizedDescription) }
        }
    }

    private var lastLLMConfig = ""

    func reloadLLM() {
        let config = "\(settings.llmBackend.rawValue)|\(settings.llmModelID)|\(settings.keepModelLoaded)"
        guard config != lastLLMConfig else { return }
        lastLLMConfig = config
        llmReady = false
        Task {
            await llm.unload()
            guard settings.llmBackend == .builtIn, settings.keepModelLoaded else { phase = .idle; return }
            llmProgress = 0
            lastLoggedPercent = -10
            phase = .loading("Lade LLM \(settings.llmModelID.components(separatedBy: "/").last ?? "") …")
            do {
                try await retrying("LLM") { try await self.llm.preload(progress: self.progressReporter()) }
                llmReady = true
                phase = .idle
            } catch { show(error: error.localizedDescription) }
        }
    }

    // MARK: - Ablauf

    func begin(ai: Bool) {
        Log.info("Taste gedrückt (KI: \(ai))")
        switch phase {
        case .recording, .transcribing, .writing: return
        default: break
        }
        guard speechReady else {
            show(error: "Spracherkennung lädt noch – bitte kurz warten.")
            return
        }
        resetTask?.cancel()
        refreshSetupHints()

        // Markierten Text sichern, bevor die Aufnahme startet – z. B. die Mail, auf die geantwortet werden soll.
        selectionTask = nil
        if settings.useSelectionAsContext && TextOutput.hasAccessibility {
            selectionTask = Task { await TextOutput.captureSelection() }
        }

        do {
            try recorder.start()
            phase = .recording(ai: ai)
            NSSound(named: "Tink")?.play()
        } catch {
            show(error: error.localizedDescription)
        }
    }

    func finish() {
        guard case .recording(let ai) = phase else { return }
        let samples = recorder.stop()
        level = 0
        Task { await process(samples: samples, forceAI: ai) }
    }

    private func process(samples: [Float], forceAI: Bool) async {
        // Unter 0,3 s: versehentlich gedrückt.
        guard Double(samples.count) > AudioRecorder.sampleRate * 0.3 else { phase = .idle; return }

        phase = .transcribing
        do {
            var text = try await transcriber.transcribe(samples, language: settings.language)
            text = TextCleanup.applyVocabulary(text, pairs: settings.vocabularyPairs)
            guard !text.isEmpty else { Log.info("Nichts erkannt (leerer Text)"); phase = .idle; return }

            let useAI = forceAI || (settings.autoDetectInstructions && IntentDetector.isInstruction(text))
            if useAI {
                phase = .writing
                let context = await selectionTask?.value
                text = try await llm.write(request: text, context: context)
            } else if settings.polishDictation {
                phase = .writing
                text = try await llm.polish(text)
            } else {
                text = TextCleanup.removeFillers(text)
            }
            deliver(text)
        } catch {
            show(error: error.localizedDescription)
        }
    }

    private func deliver(_ text: String) {
        Log.info("Ergebnis (\(text.count) Zeichen) → Zwischenablage\(settings.autoPaste && TextOutput.hasAccessibility ? " + eingefügt" : "")")
        TextOutput.copy(text)
        if settings.autoPaste && TextOutput.hasAccessibility {
            TextOutput.paste()
        }
        history.insert(text, at: 0)
        if history.count > 30 { history.removeLast() }
        phase = .done
        NSSound(named: "Pop")?.play()
        resetTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled, phase == .done { phase = .idle }
        }
    }

    /// Downloads brechen bei wackligem Internet ab – bis zu 8 Versuche. Fertig geladene Dateien bleiben im Cache.
    private func retrying(_ what: String, _ work: () async throws -> Void) async throws {
        var attempt = 1
        while true {
            do { try await work(); return } catch {
                guard attempt < 8 else { throw error }
                Log.info("\(what): Versuch \(attempt) fehlgeschlagen (\(error.localizedDescription)) – neuer Versuch …")
                phase = .loading("\(what): Verbindung abgebrochen, Versuch \(attempt + 1) von 8 …")
                try? await Task.sleep(nanoseconds: UInt64(min(30, 3 * attempt)) * 1_000_000_000)
                attempt += 1
            }
        }
    }

    private func progressReporter() -> @Sendable (Double) -> Void {
        { [weak self] value in
            Task { @MainActor in
                guard let self else { return }
                self.llmProgress = value
                let percent = Int(value * 100)
                if percent >= self.lastLoggedPercent + 10 {
                    self.lastLoggedPercent = percent - percent % 10
                    Log.info("Sprachmodell: \(percent) % geladen")
                }
            }
        }
    }

    var isLoading: Bool { if case .loading = phase { return true }; return false }

    private func show(error message: String) {
        Log.info("FEHLER: \(message)")
        if isLoading && message.hasPrefix("Spracherkennung lädt") { return }
        phase = .error(message)
        guard speechReady else { return }   // Ladefehler stehen lassen, bis neu versucht wird
        resetTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled, case .error = phase { phase = .idle }
        }
    }
}

private func AVCaptureDeviceAuthorized() -> Bool {
    AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
}
