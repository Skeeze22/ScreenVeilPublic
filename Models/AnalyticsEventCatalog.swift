import Foundation

/// Закрытый перечень пользовательских событий. Новое событие требует схемы полей
enum AnalyticsEventName: String, CaseIterable {
    case appLaunch = "app_launch"
    case firstLaunch = "app_first_launch"
    case activityDay = "user_activity_day"
    case appActiveTime = "app_active_time_spent"
    case settingsTime = "settings_time_spent"
    case settingsTab = "settings_tab_opened"
    case support = "support_contact_opened"
    case toggle = "feature_toggled"
    case menuOpened = "start_menu_opened"
    case visibility = "panels_visibility_changed"
    case closed = "panels_closed"
    case moved = "panels_moved_to_screen"
    case panelCreated = "panel_created"
    case panelDeleted = "panel_deleted"
    case presetLoaded = "preset_loaded"
    case presetSaved = "preset_saved"
    case paywallShown = "paywall_shown"
    case productsLoaded = "paywall_products_loaded"
    case productsUnavailable = "paywall_products_unavailable"
    case planSelected = "paywall_plan_selected"
    case paywallTime = "paywall_time_spent"
    case purchaseAttempt = "purchase_attempted"
    case purchased = "purchase_completed"
    case revenue = "purchase_revenue"
    case pending = "purchase_pending"
    case cancelled = "purchase_cancelled"
    case purchaseFailed = "purchase_failed"
    case restoreAttempt = "restore_attempted"
    case restored = "restore_completed"
    case restoreFailed = "restore_failed"
    case subscription = "subscription_status_changed"
}

enum AnalyticsValue: Equatable, Sendable {
    case text(String)
    case integer(Int)
    case number(Double)
    case boolean(Bool)
    var foundationValue: Any {
        switch self {
        case .text(let value): value
        case .integer(let value): value
        case .number(let value): value
        case .boolean(let value): value
        }
    }
}

struct AnalyticsRecord: Equatable {
    let name: AnalyticsEventName
    let parameters: [String: AnalyticsValue]
}

enum AnalyticsEventCatalog {
    enum Field {
        case choices(Set<String>)
        case integer(ClosedRange<Int>)
        case number(ClosedRange<Double>)
        case boolean
        case pattern(String)
        func value(_ input: Any) -> AnalyticsValue? {
            switch self {
            case .choices(let allowed):
                guard let value = input as? String, allowed.contains(value) else { return nil }
                return .text(value)
            case .integer(let range):
                guard type(of: input) == Int.self, let value = input as? Int, range.contains(value) else { return nil }
                return .integer(value)
            case .number(let range):
                guard type(of: input) == Double.self, let value = input as? Double, value.isFinite,
                    range.contains(value)
                else { return nil }
                return .number(value)
            case .boolean:
                guard type(of: input) == Bool.self, let value = input as? Bool else { return nil }
                return .boolean(value)
            case .pattern(let pattern):
                guard let value = input as? String, value.count <= 32,
                    value.range(of: pattern, options: .regularExpression) != nil
                else { return nil }
                return .text(value)
            }
        }
    }
    private static let count = Field.integer(0...1_000_000)
    private static let trigger = Field.choices(["menu", "shortcut", "settings"])
    private static let tab = Field.choices(["general", "saved_presets", "shortcuts", "about"])
    private static let source = Field.choices([
        "start_menu_cta", "settings_about_cta", "panel_create_menu", "panel_create_shortcut",
        "preset_load_menu", "preset_load_shortcut", "preset_save_menu", "preset_save_shortcut",
    ])
    private static let reason = Field.choices(Set(PaywallReason.allCases.map(\.rawValue)))
    private static var commerce: [String: Field] {
        [
            "source": source, "reason": reason, "product_id": .choices(Set(StoreProductID.all)),
            "plan": .choices(["monthly", "annual"]), "currency": .pattern("^[A-Z]{3}$"),
            "price": .number(0...1_000_000), "value": .number(0...1_000_000),
        ]
    }
    static func fields(for event: AnalyticsEventName) -> [String: Field] {
        switch event {
        case .appLaunch, .firstLaunch:
            ["app_version": .pattern("^[0-9]+(\\.[0-9]+){0,3}$"), "app_build": .pattern("^[0-9]{1,12}$")]
        case .activityDay:
            [
                "activity_date": .pattern("^[0-9]{4}-[0-9]{2}-[0-9]{2}$"), "days_active_7d": .integer(1...7),
                "days_active_30d": .integer(1...30), "days_since_install": .integer(0...100_000),
            ]
        case .appActiveTime:
            ["duration_seconds": .integer(0...31_536_000), "end_reason": .choices(["resign_active", "terminate"])]
        case .settingsTime:
            [
                "duration_seconds": .integer(0...31_536_000), "opened_tab": tab, "last_tab": tab, "selected_tab": tab,
                "close_reason": .choices(["window_closed"]),
            ]
        case .settingsTab: ["tab": tab]
        case .support: ["kind": .choices(["bug_report", "feature_request"]), "source": .choices(["settings_about"])]
        case .toggle:
            [
                "feature": .choices(["panel_controls_visible", "panel_movement_locked", "launch_at_login"]),
                "is_enabled": .boolean, "trigger": trigger,
            ]
        case .menuOpened: ["saved_presets_count": count, "active_panels_count": count]
        case .visibility: ["action": .choices(["show", "hide"]), "trigger": trigger, "panels_count": count]
        case .closed: ["trigger": trigger, "panels_count": count]
        case .moved: ["screen_index": .integer(0...100), "trigger": trigger, "panels_count": count]
        case .panelCreated:
            [
                "panel_type": .choices(["black", "glass", "blur", "color", "text", "image", "video", "web", "gif"]),
                "trigger": trigger, "active_panels_count": count,
            ]
        case .panelDeleted:
            [
                "panel_type": .choices(["black", "glass", "blur", "color", "text", "image", "video", "web", "gif"]),
                "active_panels_count": count,
            ]
        case .presetLoaded: ["trigger": trigger, "panels_count": count]
        case .presetSaved: ["mode": .choices(["fast", "named"]), "trigger": trigger, "panels_count": count]
        case .paywallShown: ["source": source, "reason": reason]
        case .productsLoaded, .productsUnavailable: ["source": source, "reason": reason, "products_count": count]
        case .planSelected, .purchaseAttempt, .purchased, .revenue, .pending, .cancelled, .purchaseFailed,
            .restoreAttempt, .restoreFailed:
            commerce
        case .restored: commerce.merging(["has_active_subscription": .boolean]) { _, value in value }
        case .paywallTime: ["source": source, "reason": reason, "duration_seconds": .integer(0...31_536_000)]
        case .subscription: ["has_active_subscription": .boolean]
        }
    }

    static func record(name: String, parameters: [String: Any]) -> AnalyticsRecord? {
        guard let event = AnalyticsEventName(rawValue: name) else { return nil }
        let schema = fields(for: event)
        var allowed: [String: AnalyticsValue] = [:]
        for (key, value) in parameters {
            if let field = schema[key], let value = field.value(value) { allowed[key] = value }
        }
        return AnalyticsRecord(name: event, parameters: allowed)
    }
}
