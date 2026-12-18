import AppKit
import SwiftUI

@Observable final class PillModel {
    enum Phase { case starting, listening, recording, processing }

    var phase = Phase.starting
    var elapsed: TimeInterval = 0
    /// The mic's level, 0 to 1.
    var level = 0.0
    var amber = false
    var noSound = false
    /// Another app holds Escape: a click on the pill sends.
    var clickToSend = false
    let label: String

    init(label: String) {
        self.label = label
    }
}

/// The floating pill: over every window and space, on the recorded display's top centre, and
/// never the key window, so the app being shown keeps the focus.
final class Pill {
    /// The pill sits this far below the menu bar.
    private static let topGap: CGFloat = 8

    let model: PillModel
    private let panel: NSPanel
    private let host: NSHostingView<PillView>
    private let screen: NSScreen

    init(label: String, screen: NSScreen, onSend: @escaping () -> Void, onCancel: @escaping () -> Void) {
        model = PillModel(label: label)
        self.screen = screen
        host = NSHostingView(rootView: PillView(model: model, onSend: onSend, onCancel: onCancel))
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.contentView = host
    }

    var windowNumber: Int { panel.windowNumber }

    func show() {
        place()
        panel.orderFrontRegardless()
    }

    /// Sizes the panel to the pill and centres it again, after a change of what it says. SwiftUI
    /// draws a change of the model on the next turn of the run loop, so the size is read then.
    func fit() {
        DispatchQueue.main.async { [self] in place() }
    }

    private func place() {
        let size = host.fittingSize
        let area = screen.visibleFrame
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - Self.topGap,
                              width: size.width, height: size.height), display: true)
    }
}

struct PillView: View {
    let model: PillModel
    let onSend: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            switch model.phase {
            case .starting:
                Circle().fill(.secondary).frame(width: 10, height: 10)
                Text("Starting")
            case .listening:
                Circle().fill(.red).frame(width: 10, height: 10)
                Text("Listening")
            case .recording:
                Circle().fill(model.amber ? .orange : .red).frame(width: 10, height: 10)
                Text(Duration.seconds(model.elapsed.rounded(.down)).formatted(.time(pattern: .minuteSecond)))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                LevelBars(level: model.level)
                Text("Showing \(Text(model.label).fontWeight(.bold))")
                    .lineLimit(1).truncationMode(.tail).frame(maxWidth: 280)
                hint
                Button(action: onCancel) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            case .processing:
                ProgressView().controlSize(.small)
                Text("Processing")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Capsule().fill(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255).opacity(0.92)))
        .contentShape(Capsule())
        .onTapGesture { if model.clickToSend { onSend() } }
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    @ViewBuilder private var hint: some View {
        if model.clickToSend {
            Text("Click the pill to send").foregroundStyle(.yellow)
        } else if model.noSound {
            Text("No sound from the mic").foregroundStyle(.yellow)
        } else {
            HStack(spacing: 6) { Key("esc"); Text("send") }
            Divider().frame(height: 16)
            HStack(spacing: 6) { Key("⌥ esc"); Text("cancel") }.foregroundStyle(.secondary)
        }
    }
}

private struct Key: View {
    let name: String

    init(_ name: String) {
        self.name = name
    }

    var body: some View {
        Text(name)
            .font(.system(size: 12))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.secondary, lineWidth: 1))
    }
}

/// The mic's level as five bars, the middle ones tallest, as a voice meter draws it.
private struct LevelBars: View {
    private static let profile = [0.35, 0.75, 1, 0.6, 0.3]
    private static let tallest: CGFloat = 14
    private static let shortest: CGFloat = 3
    let level: Double

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Self.profile.indices, id: \.self) { bar in
                Capsule().fill(.green)
                    .frame(width: 3, height: max(Self.shortest, Self.tallest * Self.profile[bar] * level))
            }
        }
        .frame(height: Self.tallest, alignment: .bottom)
    }
}
