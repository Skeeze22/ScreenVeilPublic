#if DEBUG
import AppKit
import ScreenCaptureKit
import SwiftUI

/// Проверка для development-сборки. Фильтры включают только тестовые окна
/// пиксели других приложений не захватываются, системный запрос разрешения
/// требует явного флага запуска и ручного подтверждения пользователя
@MainActor
enum CaptureProbe {
    static func run(output: URL) async {
        var report: [String: Any] = ["screenCapturePermission": CGPreflightScreenCaptureAccess(),
                                     "os": ProcessInfo.processInfo.operatingSystemVersionString,
                                     "probeVersion": 2, "startedAt": ISO8601DateFormatter().string(from: Date()),
                                     "displays": NSScreen.screens.map { screen -> [String: Any] in
                                         ["id": (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0,
                                          "appKitFrame": NSStringFromRect(screen.frame)]
                                     }]
        var windows: [NSWindow] = []
        defer {
            windows.forEach { $0.orderOut(nil); $0.close() }
            try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: output.appendingPathComponent("report.json"))
            }
        }
        guard CGPreflightScreenCaptureAccess() else {
            if ProcessInfo.processInfo.environment["SCREENVEIL_CAPTURE_REQUEST_PERMISSION"] == "1" {
                let granted = CGRequestScreenCaptureAccess()
                report["permissionRequestShown"] = true
                report["status"] = granted ? "permission_granted_restart_probe" : "permission_not_granted_yet"
            } else {
                report["status"] = "blocked_by_screen_recording_permission"
            }
            return
        }
        do {
            guard let screen = NSScreen.main else { throw PresetError.missingDisplay }
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let activationPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.regular)
            defer { NSApp.setActivationPolicy(activationPolicy) }
            let frame = CGRect(x: screen.visibleFrame.midX - 240, y: screen.visibleFrame.midY - 140,
                               width: 480, height: 280)
            let background = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            background.isReleasedWhenClosed = false
            background.backgroundColor = .red
            background.title = "ScreenVeil synthetic capture background"
            background.collectionBehavior = .fullScreenPrimary
            // Изменение тестового фона создаёт настоящие видеокадры и позволяет
            // обнаружить пустой или застывший поток при проверке фона
            var tick = 0
            let animation = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { _ in
                tick += 1
                background.backgroundColor = NSColor(calibratedRed: 1, green: tick.isMultiple(of: 2) ? 0 : 0.2, blue: 0, alpha: 1)
            }
            defer { animation.invalidate() }
            background.orderFrontRegardless()
            windows.append(background)
            let overlay = FloatingPanel(view: { Color.black }, contentRect: frame.insetBy(dx: 80, dy: 60))
            overlay.isReleasedWhenClosed = false
            overlay.title = "ScreenVeil synthetic mask"
            windows.append(overlay)
            var results: [[String: Any]] = []
            for level in PanelWindowLevel.allCases {
                overlay.setPanelLevel(level)
                overlay.orderFrontRegardless()
                // Даём WindowServer применить новый порядок наших тестовых окон
                try await Task.sleep(nanoseconds: 150_000_000)
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID ==
                    (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }),
                      let base = content.windows.first(where: { $0.windowID == CGWindowID(background.windowNumber) }),
                      let mask = content.windows.first(where: { $0.windowID == CGWindowID(overlay.windowNumber) }) else {
                    results.append(["level": level.rawValue, "status": "synthetic_window_not_shareable"])
                    continue
                }
                let configuration = SCStreamConfiguration()
                // Фильтр включённых окон обрезает содержимое и меняет начало координат
                // Размер результата должен совпадать с тестовым окном, а не со всем экраном
                configuration.width = Int(base.frame.width)
                configuration.height = Int(base.frame.height)
                configuration.scalesToFit = true
                configuration.showsCursor = false
                let composite = try await SCScreenshotManager.captureImage(
                    contentFilter: SCContentFilter(display: display, including: [base, mask]), configuration: configuration)
                let single = try await SCScreenshotManager.captureImage(
                    contentFilter: SCContentFilter(desktopIndependentWindow: base), configuration: configuration)
                // Центры обоих тестовых окон совпадают, поэтому центральная точка выборки
                // одинакова для составного захвата и захвата отдельных окон
                let x = composite.width / 2
                let y = composite.height / 2
                let color = NSBitmapImageRep(cgImage: composite).colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                let isOpaqueBlack = color.map { $0.alphaComponent > 0.99 && max($0.redComponent, $0.greenComponent, $0.blueComponent) < 0.05 } ?? false
                let singleColor = NSBitmapImageRep(cgImage: single)
                    .colorAt(x: single.width / 2, y: single.height / 2)?.usingColorSpace(.sRGB)
                let windowOnlyIsRed = singleColor.map {
                    $0.alphaComponent > 0.99 && $0.redComponent > 0.8 &&
                    $0.redComponent > $0.greenComponent + 0.5 && $0.redComponent > $0.blueComponent + 0.5
                } ?? false
                results.append(["level": level.rawValue, "compositeMasked": isOpaqueBlack,
                                "sharingType": overlay.sharingType.rawValue,
                                "windowOnlyShowsSyntheticBackground": windowOnlyIsRed,
                                "compositePixelWidth": composite.width, "compositePixelHeight": composite.height,
                                "windowOnlyCenterRGBA": singleColor.map { [$0.redComponent, $0.greenComponent, $0.blueComponent, $0.alphaComponent] } ?? []])
                if level == .screenSaver {
                    try save(composite, to: output.appendingPathComponent("synthetic-composite.png"))
                    try save(single, to: output.appendingPathComponent("synthetic-window-only.png"))
                }
            }
            report["levels"] = results
            report["staticCapturePassed"] = results.count == PanelWindowLevel.allCases.count && results.allSatisfy { $0["compositeMasked"] as? Bool == true && $0["windowOnlyShowsSyntheticBackground"] as? Bool == true }
            var streams: [[String: Any]] = []
            let mode = "windowed"
            for level in PanelWindowLevel.allCases {
                overlay.setPanelLevel(level)
                overlay.orderFrontRegardless()
                try await Task.sleep(nanoseconds: 200_000_000)
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID ==
                    (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }),
                    let base = content.windows.first(where: { $0.windowID == CGWindowID(background.windowNumber) }),
                    let mask = content.windows.first(where: { $0.windowID == CGWindowID(overlay.windowNumber) }) else {
                    streams.append(["mode": mode, "level": level.rawValue, "status": "synthetic_window_not_shareable"])
                    continue
                }
                let movie = level == .screenSaver ? output.appendingPathComponent("synthetic-\(mode).mov") : nil
                // В отличие от SCScreenshotManager, SCStream для дисплея сохраняет границы всего экрана
                // Явно обрезаем результат до тестового окна
                let crop = CGRect(x: base.frame.minX - display.frame.minX, y: base.frame.minY - display.frame.minY,
                                  width: base.frame.width, height: base.frame.height)
                var composed = try await CaptureStreamProbe.capture(filter: SCContentFilter(display: display, including: [base, mask]), width: 480, height: 280, sourceRect: crop, movie: movie)
                composed["mode"] = mode
                composed["level"] = level.rawValue
                composed["overlayOnActiveSpace"] = overlay.isOnActiveSpace
                if let movie { composed["movie"] = movie.lastPathComponent }
                let independent = try await CaptureStreamProbe.capture(filter: SCContentFilter(desktopIndependentWindow: base), width: 480, height: 280, movie: nil)
                composed["independentWindow"] = independent
                streams.append(composed)
            }
            report["streams"] = streams
            overlay.orderOut(nil)
            background.orderOut(nil)
            let otherProcess = try await OtherApplicationCaptureProbe.run(output: output)
            report["otherApplication"] = otherProcess
            let streamPassed = streams.count == 6 && streams.allSatisfy {
                $0["allFramesMasked"] as? Bool == true && $0["overlayOnActiveSpace"] as? Bool == true &&
                ($0["independentWindow"] as? [String: Any])?["allFramesShowBackground"] as? Bool == true &&
                $0["encodingError"] as? String == "" &&
                ($0["movie"] == nil || ($0["savedRecording"] as? [String: Any])?["allFramesMasked"] as? Bool == true)
            }
            report["status"] = report["staticCapturePassed"] as? Bool == true && streamPassed && otherProcess["passed"] as? Bool == true
                ? "capture_probe_passed" : "capture_needs_investigation"
        } catch {
            report["status"] = "capture_failed"
            report["error"] = error.localizedDescription
        }
    }

    private static func save(_ image: CGImage, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url)
    }
}

#endif
