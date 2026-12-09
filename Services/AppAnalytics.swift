import FirebaseAnalytics
import FirebaseCore
import Foundation

@MainActor
final class AppAnalytics {
    static let shared = AppAnalytics()
    private var engine: AnalyticsEngine?
    private init() {}

    func configure() {
        guard engine == nil, FirebaseApp.app() != nil,
            ProcessInfo.processInfo.environment["SCREENVEIL_DISABLE_ANALYTICS"] != "1"
        else { return }
        // Сбрасываем пользовательский ID, сохранённый прежними сборками
        // Собственными метаданными экземпляра Firebase управляет SDK
        Analytics.setUserID(nil)
        for key in [
            "platform", "app_version", "app_build", "subscription_status", "last_active_date", "active_days_7d",
            "active_days_30d",
        ] {
            Analytics.setUserProperty(nil, forName: key)
        }
        let created = AnalyticsEngine(sink: FirebaseAnalyticsSink(), defaults: .standard)
        engine = created
        created.launch(version: Bundle.main.appVersion, build: Bundle.main.buildNumber)
    }

    func reportFeatureUsage(name: String, parameters: [String: Any] = [:]) { engine?.emit(name, fields: parameters) }
    func reportToggle(name: String, isEnabled: Bool, trigger: String) {
        reportFeatureUsage(
            name: "feature_toggled", parameters: ["feature": name, "is_enabled": isEnabled, "trigger": trigger])
    }
    func reportSettingsTabOpened(name: String) {
        reportFeatureUsage(name: "settings_tab_opened", parameters: ["tab": name])
    }
    func reportSupportContactOpened(kind: String, source: String) {
        reportFeatureUsage(name: "support_contact_opened", parameters: ["kind": kind, "source": source])
    }
    func startAppActiveSession() { engine?.begin(.application) }
    func endAppActiveSession(reason: String) { engine?.end(.application, fields: ["end_reason": reason]) }
    func startSettingsSession(initialTab: String) {
        engine?.begin(.settings, fields: ["opened_tab": initialTab, "last_tab": initialTab])
    }
    func updateSettingsSessionCurrentTab(_ tab: String) { engine?.update(.settings, fields: ["last_tab": tab]) }
    func endSettingsSession(selectedTab: String, closeReason: String) {
        engine?.end(.settings, fields: ["selected_tab": selectedTab, "close_reason": closeReason])
    }
}

@MainActor
private final class FirebaseAnalyticsSink: AnalyticsSink {
    func log(_ record: AnalyticsRecord) {
        Analytics.logEvent(record.name.rawValue, parameters: record.parameters.mapValues(\.foundationValue))
    }
}
