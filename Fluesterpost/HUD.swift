import SwiftUI
import Combine

/// Kleine schwebende Anzeige unten in der Bildmitte – nimmt nie den Fokus.
@MainActor
final class HUDController {
    private let panel: NSPanel
    private var cancellable: AnyCancellable?

    init(state: AppState) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 54),
                        styleMask: [.nonactivatingPanel, .borderless],
                        backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: HUDView().environmentObject(state))

        cancellable = state.$phase.receive(on: RunLoop.main).sink { [weak self] phase in
            MainActor.assumeIsolated { self?.update(for: phase) }
        }
    }

    private func update(for phase: AppState.Phase) {
        switch phase {
        case .recording, .transcribing, .writing, .error:
            position()
            panel.orderFrontRegardless()
        default:
            panel.orderOut(nil)
        }
    }

    private func position() {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 80))
    }
}

struct HUDView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 12) {
            icon
            Text(state.statusText)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(width: 260, height: 54)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12)))
    }

    @ViewBuilder private var icon: some View {
        switch state.phase {
        case .recording(let ai):
            LevelBars(level: state.level, tint: ai ? .purple : .red)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        default:
            ProgressView().controlSize(.small)
        }
    }
}

struct LevelBars: View {
    let level: Float
    let tint: Color
    private let weights: [CGFloat] = [0.5, 0.8, 1.0, 0.7, 0.45]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .fill(tint)
                    .frame(width: 4, height: 6 + 20 * CGFloat(level) * weights[i])
            }
        }
        .frame(width: 30, height: 28)
        .animation(.easeOut(duration: 0.08), value: level)
    }
}
