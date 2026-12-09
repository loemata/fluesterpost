import Foundation

/// Wenn die App mit eingebauten Modellen gebaut wurde (build-local.sh --mit-modellen),
/// werden sie beim ersten Start an die Stellen kopiert, an denen die Bibliotheken sie suchen.
/// Danach ist kein Download nötig.
enum BundledModels {
    static var available: Bool {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Models") else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func installIfNeeded() async {
        guard available, let models = Bundle.main.resourceURL?.appendingPathComponent("Models") else { return }
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            let targets: [(String, URL)] = [
                ("FluidAudio", appSupport.appendingPathComponent("FluidAudio/Models")),
                ("huggingface-hub", fm.homeDirectoryForCurrentUser.appendingPathComponent(".cache/huggingface/hub")),
            ]
            for (name, destination) in targets {
                let source = models.appendingPathComponent(name)
                guard let items = try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) else { continue }
                try? fm.createDirectory(at: destination, withIntermediateDirectories: true)
                for item in items {
                    let target = destination.appendingPathComponent(item.lastPathComponent)
                    guard !fm.fileExists(atPath: target.path) else { continue }
                    do {
                        try fm.copyItem(at: item, to: target)
                        Log.info("Mitgeliefertes Modell eingerichtet: \(item.lastPathComponent)")
                    } catch {
                        Log.info("Konnte \(item.lastPathComponent) nicht einrichten: \(error.localizedDescription)")
                    }
                }
            }
        }.value
    }
}
