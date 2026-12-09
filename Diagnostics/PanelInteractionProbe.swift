#if DEBUG
import AppKit
import SwiftUI


@MainActor
enum PanelInteractionProbe {
    static func run() async -> [String: Bool] {
        var checks: [String: Bool] = [:]
        let suite = "ScreenVeil.InteractionProbe.\(UUID())"
        guard let defaults = UserDefaults(suiteName: suite) else { return ["interactionDefaults": false] }
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.controlsVisible = true
        let frame = CGRect(x: 80, y: 80, width: 360, height: 240)
        for type in PanelType.allCases {
            let session = PanelSession(type: type, frame: frame)
            let panel = RecordingDragPanel(view: { PanelView(session: session, settings: settings, onEdit: {}, onDelete: {}) }, contentRect: frame)
            panel.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(100))
            panel.contentView?.layoutSubtreeIfNeeded()
            guard let hosting = panel.contentView, let drag = findDragView(in: hosting) else {
                checks["dragArea-\(type)"] = false
                panel.close(); panel.contentView = nil
                continue
            }
            panel.makeKeyAndOrderFront(nil)
            checks["keyboardResponder-\(type)"] = panel.makeFirstResponder(hosting)
            checks["hostingHasNoOuterFocusRing-\(type)"] = hosting.focusRingType == .none
            checks["backgroundHasNoFocusRing-\(type)"] = drag.focusRingType == .none
            let center = CGPoint(x: drag.bounds.midX, y: drag.bounds.midY)
            let inParent = drag.convert(center, to: drag.superview)
            let inHostParent = drag.convert(center, to: hosting.superview)
            checks["wholePanelHit-\(type)"] = hosting.hitTest(inHostParent) === drag
            checks["dragArea-\(type)"] = drag.hitTest(inParent) === drag
            checks["firstClick-\(type)"] = drag.acceptsFirstMouse(for: nil)
            let location = drag.convert(center, to: nil)
            if let event = NSEvent.mouseEvent(with: .leftMouseDown, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1) {
                drag.mouseDown(with: event)
                checks["nativeDragDispatch-\(type)"] = panel.dragRequests == 1
                panel.setMovementLocked(true)
                checks["lockedHit-\(type)"] = drag.hitTest(inParent) == nil
                drag.mouseDown(with: event)
                checks["lockedDispatch-\(type)"] = panel.dragRequests == 1
                panel.setMovementLocked(false)
            }
            let border = drag.convert(CGPoint(x: 2, y: drag.bounds.midY), to: drag.superview)
            checks["resizeEdgeFree-\(type)"] = drag.hitTest(border) == nil
            checks["toolbarMeasured-\(type)"] = drag.controlsFrame.width > 0 && drag.controlsFrame.width < drag.bounds.width / 2
                && drag.controlsFrame.height > 0 && drag.controlsFrame.height < drag.bounds.height / 2
            drag.excludesControls = true
            let toolbar = drag.convert(CGPoint(x: drag.controlsFrame.midX, y: drag.controlsFrame.midY), to: drag.superview)
            checks["toolbarNotDragged-\(type)"] = drag.hitTest(toolbar) == nil
            panel.orderOut(nil); panel.close(); panel.contentView = nil
        }

        var contentFocusEffects: Bool?
        let focusPanel = FloatingPanel(view: {
            PanelChrome(id: UUID(), title: "Focus probe", cornerRadius: 20, controlsVisible: true,
                        onEdit: {}, onDelete: {}) {
                ProbeFocusEffectReader { contentFocusEffects = $0 }
            }
        }, contentRect: frame)
        focusPanel.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .milliseconds(100))
        if let root = focusPanel.contentView, let background = findDragView(in: root) {
            checks["focusSuppressionScopedToBackground"] = background.focusRingType == .none && contentFocusEffects == true
            checks["focusPanelHasNoOuterRing"] = root.focusRingType == .none
        } else { checks["focusSuppressionScopedToBackground"] = false }
        focusPanel.orderOut(nil); focusPanel.close(); focusPanel.contentView = nil

        let nativeWindow = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        nativeWindow.isReleasedWhenClosed = false
        nativeWindow.isMovable = true
        let root = NSView(frame: CGRect(origin: .zero, size: frame.size))
        let target = ProbeButtonTarget()
        let button = NSButton(frame: CGRect(x: 40, y: 60, width: 80, height: 30))
        button.title = "Test"
        button.target = target; button.action = #selector(ProbeButtonTarget.pressed)
        root.addSubview(button)
        let drag = PanelDragView(frame: root.bounds)
        root.addSubview(drag)
        nativeWindow.contentView = root
        let buttonPoint = CGPoint(x: button.frame.midX, y: button.frame.midY)
        checks["nativeControlsRemainClickable"] = root.hitTest(buttonPoint) === button
        let backgroundPoint = CGPoint(x: 250, y: 150)
        checks["backgroundAroundNativeControlsDrags"] = root.hitTest(backgroundPoint) === drag
        button.performClick(nil)
        checks["nativeControlActionPreserved"] = target.presses == 1
        nativeWindow.close(); nativeWindow.contentView = nil

        let host = NSHostingView(rootView: ZStack {
            ProbeNativeButton(target: target).frame(width: 80, height: 30).position(x: 80, y: 75)
            PanelDragArea(cornerRadius: 0, controlsFrame: .zero, excludesControls: false)
        }.frame(width: frame.width, height: frame.height))
        let hostedWindow = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        hostedWindow.isReleasedWhenClosed = false; hostedWindow.isMovable = true
        hostedWindow.contentView = host; hostedWindow.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()
        if let hostedButton = findButton(in: host) {
            let point = hostedButton.convert(CGPoint(x: hostedButton.bounds.midX, y: hostedButton.bounds.midY), to: host.superview)
            let hit = host.hitTest(point)
            checks["hostedNativeControlNotDragged"] = hit != nil && !(hit is PanelDragView)
            hostedButton.performClick(nil)
            checks["hostedNativeControlActionPreserved"] = target.presses == 2
        } else { checks["hostedNativeControlNotDragged"] = false }
        hostedWindow.orderOut(nil); hostedWindow.close(); hostedWindow.contentView = nil

        let panels = PanelCoordinator(settings: settings,
            makeWindow: { session, close, edit in NativePanelWindow(session: session, settings: settings, onClose: close, onEdit: edit) }, edit: { _ in }, closeEditor: { _ in })
        let session = panels.add(type: .Color, frame: frame)
        let original = session.settings
        let editor = PanelEditSession(initial: original, preview: { session.settings = $0 }) { session.settings = $0 }
        editor.draft.content = .color(Color(red: 1, green: 0, blue: 0))
        editor.draft.cornerRadius = 3
        editor.draft.level = .floating
        try? await Task.sleep(for: .milliseconds(100))
        let window = NSApp.windows.first { $0.identifier?.rawValue == session.id.uuidString }
        checks["liveLevelBeforeSave"] = window?.level == .floating && !editor.didCommit
        checks["liveColorBeforeSave"] = redCenter(window?.contentView)
        checks["liveCornerBeforeSave"] = session.settings.cornerRadius == 3
        editor.cancel()
        try? await Task.sleep(for: .milliseconds(100))
        checks["cancelRestoresNativeLevel"] = window?.level == original.level.nsWindowLevel
        checks["cancelRestoresSettings"] = session.settings == original
        checks["cancelRestoresRenderedColor"] = !redCenter(window?.contentView)
        panels.closeAll()
        return checks
    }

    private static func findDragView(in view: NSView) -> PanelDragView? {
        if let drag = view as? PanelDragView { return drag }
        for child in view.subviews { if let drag = findDragView(in: child) { return drag } }
        return nil
    }

    private static func findButton(in view: NSView) -> NSButton? {
        if let button = view as? NSButton { return button }
        for child in view.subviews { if let button = findButton(in: child) { return button } }
        return nil
    }

    private static func redCenter(_ view: NSView?) -> Bool {
        guard let view else { return false }
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let color = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB) else { return false }
        return color.redComponent > 0.8 && color.greenComponent < 0.2 && color.blueComponent < 0.2
    }
}

@MainActor
private struct ProbeFocusEffectReader: View {
    @Environment(\.isFocusEffectEnabled) private var effectsEnabled
    let onRead: (Bool) -> Void
    var body: some View { Color.black.onAppear { onRead(effectsEnabled) } }
}

@MainActor
private struct ProbeNativeButton: NSViewRepresentable {
    let target: ProbeButtonTarget
    func makeNSView(context: Context) -> NSButton { NSButton(title: "Test", target: target, action: #selector(ProbeButtonTarget.pressed)) }
    func updateNSView(_ nsView: NSButton, context: Context) {}
}

@MainActor
private final class ProbeButtonTarget: NSObject {
    var presses = 0
    @objc func pressed() { presses += 1 }
}

@MainActor
private final class RecordingDragPanel: FloatingPanel<PanelView> {
    var dragRequests = 0
    override func performDrag(with event: NSEvent) { dragRequests += 1 }
}
#endif
