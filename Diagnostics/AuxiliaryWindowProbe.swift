#if DEBUG
import AppKit

@MainActor
enum AuxiliaryWindowProbe {
    static func run() -> [String: Bool] {
        let windows = AuxiliaryWindowCoordinator(purchasing: ProbePurchasing(), subscription: ProbeSubscription(), analytics: ProbeAnalytics())
        var checks: [String: Bool] = [:]
        windows.showInstructions(); windows.showInstructions()
        checks["instructionsWindowReused"] = windows.openWindowCount == 1 && count(.instructions) == 1
        checks["utilitiesAboveDefaultMask"] = (NSApp.windows.first { $0.identifier?.rawValue == AuxiliaryWindowID.instructions.nativeIdentifier }?.level.rawValue ?? 0) > NSWindow.Level.screenSaver.rawValue
        windows.closeAll()
        windows.showSavePreset(save: { _ in }); windows.showSavePreset(save: { _ in })
        checks["saveWindowReused"] = windows.openWindowCount == 1 && count(.savePreset) == 1
        windows.closeAll()
        windows.showPaywall(reason: .manual, source: "probe"); windows.showPaywall(reason: .manual, source: "probe")
        checks["paywallWindowReused"] = windows.openWindowCount == 1 && count(.paywall) == 1
        windows.closeAll()
        checks["auxiliaryWindowsClosed"] = windows.openWindowCount == 0 && [.instructions, .savePreset, .paywall].allSatisfy { count($0) == 0 }
        let bounds = CGRect(x: -800, y: 100, width: 800, height: 600)
        let style: NSWindow.StyleMask = [.titled, .closable]
        let rect = AuxiliaryWindowLayout.contentRect(size: CGSize(width: 560, height: 860), bounds: bounds, style: style)
        checks["utilityFrameFitsSmallDisplay"] = bounds.contains(NSWindow.frameRect(forContentRect: rect, styleMask: style))
        return checks
    }
    private static func count(_ id: AuxiliaryWindowID) -> Int {
        NSApp.windows.filter { $0.isVisible && $0.identifier?.rawValue == id.nativeIdentifier }.count
    }
}

@MainActor private final class ProbePurchasing: Purchasing {
    func products() async throws -> [StoreProduct] { [] }
    func purchase(id: String) async throws -> PurchaseOutcome { .cancelled }
    func restore() async throws {}
}
@MainActor private final class ProbeSubscription: SubscriptionChecking {
    var hasActiveSubscription: Bool { false }
    func refresh() async throws -> Bool { false }
}
@MainActor private final class ProbeAnalytics: AnalyticsReporting {
    func event(_ name: String, parameters: [String: Any]) {}
}
#endif
