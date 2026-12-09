import Foundation
import Combine

@MainActor
protocol AnalyticsReporting: AnyObject {
    func event(_ name: String, parameters: [String: Any])
}

@MainActor
protocol DisplayProviding: AnyObject {
    var displays: [PanelDisplay] { get }
    var pointer: CGPoint { get }
}

struct PresetSummary: Identifiable, Equatable {
    let number: Int
    let name: String
    var id: Int { number }
}

@MainActor
protocol PresetStoring: AnyObject {
    func list() throws -> [PresetSummary]
    func panels(number: Int) throws -> [PanelSnapshot]
    func save(name: String, panels: [PanelSnapshot]) throws
}

@MainActor
protocol SubscriptionChecking: AnyObject {
    var hasActiveSubscription: Bool { get }
    func refresh() async throws -> Bool
}

extension SubscriptionState: SubscriptionChecking {}

enum ShortcutCommand: Hashable {
    case show, hide, toggleControls, toggleMovementLock, saveFast, saveNamed, closeAll
    case panel(PanelType), screen(Int), preset(PresetShortcutSlot)
}

@MainActor
protocol ShortcutRegistering: AnyObject {
    func start(handler: @escaping (ShortcutCommand) -> Void)
    func stop()
}

@MainActor
protocol AppRouting: AnyObject {
    func showPaywall(reason: PaywallReason, source: String)
    func showInstructions()
    func showSavePreset(save: @escaping (String) async throws -> Void)
    func edit(_ session: PanelSession)
    func closeEditor(for panelID: UUID)
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var controlsVisible = true
    @Published var movementLocked: Bool {
        didSet { defaults.set(movementLocked, forKey: "panelsMovementLocked") }
    }
    @Published var showIconInDock: Bool {
        didSet { defaults.set(showIconInDock, forKey: "showIconInDock") }
    }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if !defaults.bool(forKey: "FirstTime") {
            defaults.set(true, forKey: "FirstTime")
            defaults.set(true, forKey: "showIconInDock")
        }
        movementLocked = defaults.bool(forKey: "panelsMovementLocked")
        showIconInDock = defaults.bool(forKey: "showIconInDock")
    }

    func selectedPreset(slot: PresetShortcutSlot) -> Int? {
        PresetAssignmentStorage.number(for: slot, defaults: defaults)
    }

    func assignPreset(_ number: Int?, to slot: PresetShortcutSlot) {
        objectWillChange.send()
        PresetAssignmentStorage.set(number, for: slot, defaults: defaults)
    }
}
