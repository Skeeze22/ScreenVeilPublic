import AppKit
import KeyboardShortcuts

@MainActor
final class SystemDisplays: DisplayProviding {
    var displays: [PanelDisplay] { PanelDisplay.current }
    var pointer: CGPoint { NSEvent.mouseLocation }
}

@MainActor
final class FirebaseAnalyticsClient: AnalyticsReporting {
    func event(_ name: String, parameters: [String: Any]) { AppAnalytics.shared.reportFeatureUsage(name: name, parameters: parameters) }
}

@MainActor
final class KeyboardShortcutRegistry: ShortcutRegistering {
    private var installed = false
    func start(handler: @escaping (ShortcutCommand) -> Void) {
        guard !installed else { return }
        installed = true
        let commands: [(KeyboardShortcuts.Name, ShortcutCommand)] = [
            (.toggleAllPanelsOpen, .show), (.toggleAllPanelsClose, .hide), (.toggleAllButtons, .toggleControls),
            (.togglePanelsMovementLock, .toggleMovementLock), (.saveAllPanelsFast, .saveFast),
            (.saveAllPanelsWithName, .saveNamed), (.closeAllPanels, .closeAll),
            (.black, .panel(.Black)), (.glass, .panel(.Glass)), (.blur, .panel(.Blur)), (.color, .panel(.Color)),
            (.text, .panel(.Text)), (.image, .panel(.Image)), (.video, .panel(.Video)), (.web, .panel(.Web)), (.gif, .panel(.GIF)),
            (.screen1, .screen(0)), (.screen2, .screen(1)), (.screen3, .screen(2)),
            (.preset1, .preset(.first)), (.preset2, .preset(.second)), (.preset3, .preset(.third))
        ]
        for (name, command) in commands { KeyboardShortcuts.onKeyUp(for: name) { handler(command) } }
    }
    func stop() {
        guard installed else { return }
        installed = false
        KeyboardShortcuts.removeAllHandlers()
    }
}
