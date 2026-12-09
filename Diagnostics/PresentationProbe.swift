#if DEBUG
import AppKit
import SwiftUI

@MainActor
enum PresentationProbe {
    static func run(output: URL) async {
        var checks: [String: Bool] = [:]
        var screenshots: [String] = []
        var accessibilityStatus = "not_checked"
        var accessibilityChecks: [String: Bool] = [:]
        let requested = ProcessInfo.processInfo.environment["SCREENVEIL_PROBE_LANGUAGE"] ?? "en"
        let expected = ["en", "ru", "de", "fr", "es"].contains(requested) ? requested : "en"
        let actual = Bundle.main.preferredLocalizations.first ?? ""
        checks["languageResolved"] = actual == expected
        checks["instructionsTranslated"] = !String(localized: "Instructions_markdown").isEmpty && String(localized: "Instructions_markdown") != "Instructions_markdown"
        checks["mediaLabelsTranslated"] = String(localized: "Media_file") != "Media_file"
        do {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            for scheme in [ColorScheme.light, .dark] {
                let name = scheme == .light ? "light" : "dark"
                let instructions = try await snapshot(InstructionsView(), size: CGSize(width: 500, height: 720), scheme: scheme,
                    to: output.appendingPathComponent("instructions-\(name).png"))
                checks["instructions-\(name)"] = instructions
                screenshots.append("instructions-\(name).png")
                for type in [PanelType.Text, .Video, .Web, .Color] {
                    var values = PanelSettingsValues.defaults(for: type)
                    if type == .Text { values.text = "ScreenVeil — keyboard and VoiceOver" }
                    let editor = ScrollView { PanelSettingsView(initial: values, onSave: { _ in }, onClose: {}) }
                    let file = "editor-\(type)-\(name).png"
                    checks[file] = try await snapshot(editor, size: CGSize(width: 440, height: 650), scheme: scheme, to: output.appendingPathComponent(file))
                    screenshots.append(file)
                }
            }
            checks.merge(await MediaInteropProbe.run()) { _, value in value }
            // Настоящее дерево доступности NSHostingView проверяется ещё до наведения мыши
            let id = UUID()
            let panel = PanelChrome(id: id, title: "ScreenVeil test", cornerRadius: 20, controlsVisible: true, onEdit: {}, onDelete: {}) { Color.black }
            let hosting = NSHostingView(rootView: VStack {
                Button("ScreenVeil AX control") {}.accessibilityIdentifier("probe.control")
                panel
            }.environment(\.accessibilityEnabled, true))
            hosting.frame = CGRect(x: 0, y: 0, width: 320, height: 220)
            let window = NSWindow(contentRect: CGRect(x: 40, y: 40, width: 320, height: 220), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = hosting
            NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            defer { window.orderOut(nil); window.close() }
            try await Task.sleep(nanoseconds: 150_000_000)
            hosting.layoutSubtreeIfNeeded()
            _ = hosting.accessibilityHitTest(window.convertPoint(toScreen: CGPoint(x: 20, y: 200)))
            let entries = accessibilityEntries(hosting)
            if entries.contains(where: { $0["id"] == "probe.control" }) {
                accessibilityStatus = "checked"
                accessibilityChecks["closeButtonAccessibleWithoutHover"] = entries.contains { $0["id"] == "panel.close.\(id.uuidString)" && $0["role"] == "AXButton" && $0["label"] == String(localized: "Delete_panel") }
                accessibilityChecks["settingsButtonAccessibleWithoutHover"] = entries.contains { $0["id"] == "panel.settings.\(id.uuidString)" && $0["role"] == "AXButton" && $0["label"] == String(localized: "Panel_settings") }
            } else { accessibilityStatus = "unavailable_even_for_standard_button" }
            window.selectNextKeyView(nil)
            checks["hostingAcceptsKeyboardFocus"] = window.firstResponder !== window && window.firstResponder != nil
            if let data = try? JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted]) { try data.write(to: output.appendingPathComponent("accessibility.json")) }
            let diagnostics: [String: Any] = ["viewFrame": NSStringFromRect(hosting.frame), "windowFrame": NSStringFromRect(window.frame), "isVisible": window.isVisible,
                "nativeChildCount": hosting.subviews.count, "childrenInNavigationOrder": hosting.accessibilityChildrenInNavigationOrder()?.count ?? -1]
            if let data = try? JSONSerialization.data(withJSONObject: diagnostics, options: [.prettyPrinted]) { try data.write(to: output.appendingPathComponent("accessibility-context.json")) }
        } catch { checks["renderError"] = false }
        let passed = checks.values.allSatisfy { $0 } && accessibilityChecks.values.allSatisfy { $0 }
        let status = !passed ? "presentation_probe_failed" : accessibilityStatus == "checked" ? "presentation_probe_passed" : "presentation_probe_partial"
        let report: [String: Any] = ["status": status,
            "requestedLanguage": requested, "resolvedLanguage": actual, "assertions": checks, "screenshots": screenshots,
            "accessibilityInspection": accessibilityStatus, "accessibilityChecks": accessibilityChecks]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: output.appendingPathComponent("report.json"))
        }
    }

    private static func snapshot<Content: View>(_ content: Content, size: CGSize, scheme: ColorScheme, to url: URL) async throws -> Bool {
        let hosting = NSHostingView(rootView: content
            .frame(width: size.width, height: size.height)
            .background(scheme == .light ? Color.white : Color(white: 0.1))
            .preferredColorScheme(scheme).environment(\.colorScheme, scheme))
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: scheme == .light ? .accessibilityHighContrastAqua : .accessibilityHighContrastDarkAqua)
        window.contentView = hosting; window.orderFrontRegardless()
        defer { window.orderOut(nil); window.close() }
        try await Task.sleep(nanoseconds: 80_000_000)
        hosting.layoutSubtreeIfNeeded()
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return false }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return false }
        try data.write(to: url)
        return bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0
    }

    private static func accessibilityEntries(_ root: any NSAccessibilityProtocol, depth: Int = 0) -> [[String: String]] {
        guard depth < 20 else { return [] }
        var result = [["id": root.accessibilityIdentifier() ?? "", "role": root.accessibilityRole()?.rawValue ?? "",
                       "label": root.accessibilityLabel() ?? ""]]
        for child in root.accessibilityChildren() ?? [] {
            if let child = child as? any NSAccessibilityProtocol { result += accessibilityEntries(child, depth: depth + 1) }
        }
        return result
    }
}
#endif
