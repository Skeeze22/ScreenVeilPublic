import Foundation

enum PaywallReason: String, CaseIterable {
    case dynamicPanelLimit = "dynamic_panel_limit"
    case savedPresetLimit = "saved_presets_limit"
    case totalPanelLimit = "total_panels_limit"
    case manual = "manual_open"

    var message: String? {
        switch self {
        case .dynamicPanelLimit: String(localized: "Buy_pro_reason_0")
        case .savedPresetLimit: String(localized: "Buy_pro_reason_1")
        case .totalPanelLimit: String(localized: "Buy_pro_reason_2")
        case .manual: nil
        }
    }
}

enum SaveMode: String { case fast, named }

enum FeatureAccess {
    static let freePresetLimit = 2
    static let freePanelLimit = 6
    static let freeDynamicPanelLimit = 1

    static func canSavePreset(isPro: Bool, count: Int) -> Bool {
        isPro || count < freePresetLimit
    }

    static func panelLimitReason(isPro: Bool, total: Int, dynamic: Int) -> PaywallReason? {
        guard !isPro else { return nil }
        if total > freePanelLimit { return .totalPanelLimit }
        if dynamic > freeDynamicPanelLimit { return .dynamicPanelLimit }
        return nil
    }
}
