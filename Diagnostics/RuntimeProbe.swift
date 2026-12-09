#if DEBUG
import AppKit
import Foundation

/// Проверяет настоящий мост к AppKit в изолированном development-приложении
@MainActor
enum RuntimeProbe {
    static func run(runtime: ApplicationRuntime, output: URL) async {
        let previousLock = runtime.settings.movementLocked
        defer { runtime.settings.movementLocked = previousLock }
        var assertions: [String: Bool] = [:]
        var message: String?
        var frameDiagnostics: [String: String] = [:]
        do {
            guard let menu = runtime.menu, let screen = NSScreen.main else { throw PresetError.missingDisplay }
            let frame = CGRect(x: screen.visibleFrame.midX - 150, y: screen.visibleFrame.midY - 150, width: 300, height: 300)
            var first: PanelSession? = menu.panels.add(type: .Black, frame: frame)
            guard let id = first?.id else { throw PresetError.panelDeleted }
            let releasedSession = WeakProbeReference(first)
            let releasedWindow = WeakProbeReference(NSApp.windows.first { $0.identifier?.rawValue == id.uuidString })
            for type in PanelType.allCases where type != .Black { menu.panels.add(type: type, frame: frame) }
            assertions["nineNativePanels"] = menu.panels.sessions.count == 9
            if let session = first { runtime.windows.edit(session); runtime.windows.edit(session) }
            assertions["editorReused"] = runtime.windows.openWindowCount == 1
            menu.panels.hideAll()
            assertions["hideRetainsSessions"] = menu.panels.sessions.count == 9 && menu.panels.sessions.allSatisfy { !$0.isVisible }
            assertions["nativeWindowHidden"] = releasedWindow.value?.isVisible == false
            menu.panels.showAll()
            assertions["nativeWindowShown"] = releasedWindow.value?.isVisible == true
            runtime.settings.movementLocked = true
            assertions["nativeMoveAndResizeLocked"] = releasedWindow.value?.isMovable == false && releasedWindow.value?.styleMask.contains(.resizable) == false
            first?.settings.level = .floating
            assertions["nativeLevelMirrorsModel"] = releasedWindow.value?.level == .floating
            first?.frame = frame.offsetBy(dx: 20, dy: 15)
            try await Task.sleep(for: .milliseconds(20))
            frameDiagnostics["afterModel"] = "model=\(String(describing: first?.frame)); native=\(String(describing: releasedWindow.value?.frame))"
            assertions["modelFrameUpdatesWindow"] = releasedWindow.value?.frame == first?.frame
            let moved = frame.offsetBy(dx: 40, dy: 30)
            releasedWindow.value?.setFrame(moved, display: true)
            frameDiagnostics["afterNative"] = "requested=\(moved); model=\(String(describing: first?.frame)); native=\(String(describing: releasedWindow.value?.frame))"
            if let actual = releasedWindow.value?.frame {
                assertions["nativeMoveUpdatesModel"] = first?.frame == actual
                    && abs(actual.minX - moved.minX) <= 1 && abs(actual.minY - moved.minY) <= 1
                    && actual.size == moved.size
            } else { assertions["nativeMoveUpdatesModel"] = false }
            menu.panels.close(id: id)
            first = nil
            for _ in 0..<20 {
                if releasedSession.value == nil && releasedWindow.value == nil { break }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            assertions["closedPanelReleased"] = releasedSession.value == nil
            assertions["closedNativeWindowReleased"] = releasedWindow.value == nil
            assertions["closingPanelClosesItsEditor"] = runtime.windows.openWindowCount == 0
            assertions["otherPanelsUnaffected"] = menu.panels.sessions.count == 8
            menu.panels.closeAll()
            assertions["closeAllReleasesOwnership"] = menu.panels.sessions.isEmpty
            assertions.merge(AuxiliaryWindowProbe.run()) { _, value in value }
            assertions.merge(await PanelInteractionProbe.run()) { _, value in value }
        } catch { message = error.localizedDescription }
        let passed = !assertions.isEmpty && assertions.values.allSatisfy { $0 } && message == nil
        var report: [String: Any] = ["status": passed ? "runtime_probe_passed" : "runtime_probe_failed", "assertions": assertions, "frameDiagnostics": frameDiagnostics]
        if let message { report["error"] = message }
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: output.appendingPathComponent("report.json"))
        }
    }
}
private final class WeakProbeReference<Value: AnyObject> {
    weak var value: Value?
    init(_ value: Value?) { self.value = value }
}
#endif
