import Foundation

@MainActor
protocol AnalyticsSink: AnyObject {
    func log(_ record: AnalyticsRecord)
}

/// Главный актор изолирует календарь, форматирование дат, настройки и сессии
/// Календарные часы определяют дни активности, монотонное время - длительности
@MainActor
final class AnalyticsEngine {
    enum Session: Hashable { case application, settings }
    private struct Interval {
        let started: TimeInterval
        var fields: [String: Any]
    }
    private let sink: any AnalyticsSink
    private let defaults: UserDefaults
    private let now: () -> Date
    private let uptime: () -> TimeInterval
    private let calendar: Calendar
    private var sessions: [Session: Interval] = [:]
    private var launched = false

    init(
        sink: any AnalyticsSink, defaults: UserDefaults, now: @escaping () -> Date = Date.init,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, calendar: Calendar? = nil
    ) {
        self.sink = sink
        self.defaults = defaults
        self.now = now
        self.uptime = uptime
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .autoupdatingCurrent
        self.calendar = calendar ?? gregorian
    }

    func launch(version: String, build: String) {
        guard !launched else { return }
        launched = true
        if defaults.object(forKey: "analytics.installTimestamp") == nil {
            defaults.set(now().timeIntervalSince1970, forKey: "analytics.installTimestamp")
        }
        emit("app_launch", fields: ["app_version": version, "app_build": build])
        if !defaults.bool(forKey: "analytics.firstLaunchTracked") {
            emit("app_first_launch", fields: ["app_version": version, "app_build": build])
            defaults.set(true, forKey: "analytics.firstLaunchTracked")
        }
    }

    func emit(_ name: String, fields: [String: Any] = [:]) {
        guard let record = AnalyticsEventCatalog.record(name: name, parameters: fields) else { return }
        recordObservedDay()
        sink.log(record)
    }

    func begin(_ session: Session, fields: [String: Any] = [:]) {
        recordObservedDay()
        guard sessions[session] == nil else { return }
        sessions[session] = Interval(started: uptime(), fields: fields)
    }
    func update(_ session: Session, fields: [String: Any]) {
        guard var interval = sessions[session] else { return }
        interval.fields.merge(fields) { _, value in value }
        sessions[session] = interval
    }
    func end(_ session: Session, fields: [String: Any]) {
        guard let interval = sessions.removeValue(forKey: session) else { return }
        var payload = interval.fields.merging(fields) { _, value in value }
        let elapsed = uptime() - interval.started
        payload["duration_seconds"] = elapsed.isFinite ? Int(min(max(elapsed, 0), 31_536_000)) : 0
        emit(session == .application ? "app_active_time_spent" : "settings_time_spent", fields: payload)
    }

    /// Активность - наблюдаемый запуск, активация или команда
    private func recordObservedDay() {
        let today = calendar.startOfDay(for: now())
        let cutoff = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let stored = defaults.array(forKey: "analytics.activityDays") as? [Double] ?? []
        var days = Set(
            stored.map { calendar.startOfDay(for: Date(timeIntervalSince1970: $0)) }.filter {
                $0 >= cutoff && $0 <= today
            })
        guard !days.contains(today) else { return }
        days.insert(today)
        defaults.set(days.sorted().map(\.timeIntervalSince1970), forKey: "analytics.activityDays")
        let week = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let installed = Date(
            timeIntervalSince1970: defaults.object(forKey: "analytics.installTimestamp") as? Double
                ?? now().timeIntervalSince1970)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let fields: [String: Any] = [
            "activity_date": formatter.string(from: today), "days_active_7d": days.filter { $0 >= week }.count,
            "days_active_30d": days.count,
            "days_since_install": max(
                0, calendar.dateComponents([.day], from: calendar.startOfDay(for: installed), to: today).day ?? 0),
        ]
        if let record = AnalyticsEventCatalog.record(name: "user_activity_day", parameters: fields) { sink.log(record) }
    }
}
