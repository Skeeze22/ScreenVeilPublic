import AppKit
import SwiftUI

/// Нативная область захвата покрывает фон панели
struct PanelDragArea: NSViewRepresentable {
    let cornerRadius: CGFloat
    let controlsFrame: CGRect
    let excludesControls: Bool

    func makeNSView(context: Context) -> PanelDragView { PanelDragView(frame: .zero) }
    func updateNSView(_ view: PanelDragView, context: Context) {
        view.cornerRadius = cornerRadius
        view.controlsFrame = controlsFrame
        view.excludesControls = excludesControls
        view.focusRingType = context.environment.isFocusEffectEnabled ? .default : .none
    }
}

final class PanelDragView: NSView {
    var cornerRadius: CGFloat = 0
    var controlsFrame: CGRect = .zero
    var excludesControls = false
    private var checkingUnderlyingControl = false
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        focusRingType = .none
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !checkingUnderlyingControl, let window, window.isMovable else { return nil }
        let local = convert(point, from: superview)
        let border: CGFloat = window.styleMask.contains(.resizable) ? 6 : 0
        guard bounds.insetBy(dx: border, dy: border).contains(local),
              !(excludesControls && controlsFrame.contains(local)),
              NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).contains(local) else { return nil }
        // Нативные кнопки и ползунки плеера сохраняют собственную обработку мыши.
        guard !hasUnderlyingControl(at: local, in: window) else { return nil }
        return self
    }

    private func hasUnderlyingControl(at point: NSPoint, in window: NSWindow) -> Bool {
        guard let root = window.contentView, root !== self else { return false }
        checkingUnderlyingControl = true
        defer { checkingUnderlyingControl = false }
        var view = root.hitTest(convert(point, to: root.superview))
        while let current = view, current !== root {
            if current is NSControl { return true }
            view = current.superview
        }
        return false
    }

    override func mouseDown(with event: NSEvent) {
        guard let window, window.isMovable else { return }
        window.performDrag(with: event)
    }
}
