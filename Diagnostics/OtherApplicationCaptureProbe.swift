#if DEBUG
import AppKit
import ScreenCaptureKit
import SwiftUI

/// Межпроцессная проверка native fullscreen и фильтра захвата одного приложения
/// Все включённые в захват пиксели принадлежат тестовым окнам этого проекта
@MainActor
enum OtherApplicationCaptureProbe {
    static func run(output: URL) async throws -> [String: Any] {
        // Файлы межпроцессного обмена находятся во временном каталоге
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenVeilCapture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in ["state.json", "command.txt"] { try? FileManager.default.removeItem(at: directory.appendingPathComponent(name)) }
        var environment = ProcessInfo.processInfo.environment
        environment.removeValue(forKey: "SCREENVEIL_CAPTURE_PROBE_OUTPUT")
        environment.removeValue(forKey: "SCREENVEIL_RUNTIME_PROBE_OUTPUT")
        environment["SCREENVEIL_CAPTURE_BACKGROUND_OUTPUT"] = directory.path
        environment["SCREENVEIL_DATA_DIRECTORY"] = directory.appendingPathComponent("Data").path
        environment["SCREENVEIL_DISABLE_ANALYTICS"] = "1"
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = true
        configuration.environment = environment
        guard let sourcePath = environment["SCREENVEIL_CAPTURE_SOURCE_APP"] else { throw ProbeError(message: "Launch the capture probe through script/build_and_run.sh.") }
        let helper = try await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: sourcePath), configuration: configuration)
        defer {
            try? "quit".write(to: directory.appendingPathComponent("command.txt"), atomically: true, encoding: .utf8)
            helper.terminate()
            try? FileManager.default.removeItem(at: directory)
        }
        let overlay = FloatingPanel(view: { Color.black }, contentRect: CGRect(x: 0, y: 0, width: 320, height: 160))
        overlay.title = "ScreenVeil cross-process synthetic mask"
        defer { overlay.orderOut(nil); overlay.close() }
        var results: [[String: Any]] = []
        var sourceWindowID: CGWindowID?
        var sourceDisplayID: CGDirectDisplayID?
        do {
            for mode in ["windowed", "fullscreen"] {
                if mode == "fullscreen" {
                    overlay.orderOut(nil)
                    try "fullscreen".write(to: directory.appendingPathComponent("command.txt"), atomically: true, encoding: .utf8)
                }
                let state = try await waitForState(at: directory, fullscreen: mode == "fullscreen")
                guard let windowID = state["windowID"] as? Int, let displayID = state["displayID"] as? UInt32,
                      let frame = state["frame"] as? [String: Double], let x = frame["x"], let y = frame["y"],
                      let width = frame["width"], let height = frame["height"] else { throw CocoaError(.fileReadCorruptFile) }
                sourceWindowID = CGWindowID(windowID)
                sourceDisplayID = displayID
                overlay.setFrame(CGRect(x: x + width / 2 - 160, y: y + height / 2 - 80, width: 320, height: 160), display: true)
                for level in PanelWindowLevel.allCases {
                    overlay.setPanelLevel(level)
                    overlay.orderFrontRegardless()
                    try await Task.sleep(nanoseconds: 200_000_000)
                    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                    guard let display = content.displays.first(where: { $0.displayID == displayID }),
                          let base = content.windows.first(where: { $0.windowID == CGWindowID(windowID) }),
                          let mask = content.windows.first(where: { $0.windowID == CGWindowID(overlay.windowNumber) }),
                          let application = content.applications.first(where: { $0.processID == helper.processIdentifier }) else {
                        throw ProbeError(message: "Synthetic source or mask is missing from the active Space.")
                    }
                    let crop = CGRect(x: base.frame.minX - display.frame.minX, y: base.frame.minY - display.frame.minY, width: base.frame.width, height: base.frame.height)
                    let movie = level == .screenSaver ? output.appendingPathComponent("synthetic-other-app-\(mode).mov") : nil
                    var result = try await CaptureStreamProbe.capture(filter: SCContentFilter(display: display, including: [base, mask]), width: 480, height: 280, sourceRect: crop, movie: movie)
                    result["mode"] = mode
                    result["level"] = level.rawValue
                    result["overlayOnActiveSpace"] = overlay.isOnActiveSpace
                    result["sourceProcessID"] = helper.processIdentifier
                    result["sourceDisplayID"] = displayID
                    result["sourceWindowID"] = windowID
                    result["sourceWindowFrame"] = state["frame"]
                    result["overlayProcessID"] = ProcessInfo.processInfo.processIdentifier
                    result["sourceAppIsFrontmost"] = NSWorkspace.shared.frontmostApplication?.processIdentifier == helper.processIdentifier
                    result["nativeFullscreen"] = state["fullscreen"]
                    let applicationMovie = mode == "fullscreen" && level == .screenSaver ? output.appendingPathComponent("synthetic-application-only.mov") : nil
                    var applicationOnly = try await CaptureStreamProbe.capture(
                        filter: SCContentFilter(display: display, including: [application], exceptingWindows: []),
                        width: 480, height: 280, sourceRect: crop, movie: applicationMovie)
                    if let applicationMovie { applicationOnly["movie"] = applicationMovie.lastPathComponent }
                    result["applicationOnly"] = applicationOnly
                    if let movie { result["movie"] = movie.lastPathComponent }
                    results.append(result)
                }
            }
            guard let sourceWindowID, let sourceDisplayID else { throw ProbeError(message: "Synthetic source IDs were not reported.") }
            let visibility = try await checkVisibility(of: overlay, sourceWindowID: sourceWindowID, displayID: sourceDisplayID)
            try "windowed".write(to: directory.appendingPathComponent("command.txt"), atomically: true, encoding: .utf8)
            _ = try await waitForState(at: directory, fullscreen: false)
            let passed = visibility["passed"] as? Bool == true && results.count == 12 && results.allSatisfy {
                $0["allFramesMasked"] as? Bool == true && $0["overlayOnActiveSpace"] as? Bool == true &&
                $0["sourceAppIsFrontmost"] as? Bool == true &&
                ($0["applicationOnly"] as? [String: Any])?["allFramesShowBackground"] as? Bool == true &&
                ($0["movie"] == nil || ($0["savedRecording"] as? [String: Any])?["allFramesMasked"] as? Bool == true) &&
                ($0["applicationOnly"] as? [String: Any])?["encodingError"] as? String == "" &&
                (($0["applicationOnly"] as? [String: Any])?["movie"] == nil ||
                 (($0["applicationOnly"] as? [String: Any])?["savedRecording"] as? [String: Any])?["allFramesShowBackground"] as? Bool == true)
            }
            return ["passed": passed, "streams": results, "visibility": visibility, "fullscreenExited": true]
        } catch {
            var report: [String: Any] = ["passed": false, "streams": results, "error": error.localizedDescription]
            if let data = try? Data(contentsOf: directory.appendingPathComponent("state.json")),
               let state = try? JSONSerialization.jsonObject(with: data) { report["lastSourceState"] = state }
            return report
        }
    }

    private static func checkVisibility(of overlay: NSWindow, sourceWindowID: CGWindowID, displayID: CGDirectDisplayID) async throws -> [String: Any] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let base = content.windows.first(where: { $0.windowID == sourceWindowID }),
              let mask = content.windows.first(where: { $0.windowID == CGWindowID(overlay.windowNumber) }),
              let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ProbeError(message: "Synthetic windows are missing during visibility checks.")
        }
        let crop = CGRect(x: base.frame.minX - display.frame.minX, y: base.frame.minY - display.frame.minY, width: base.frame.width, height: base.frame.height)
        let filter = SCContentFilter(display: display, including: [base, mask])
        overlay.orderOut(nil)
        try await Task.sleep(nanoseconds: 200_000_000)
        let hidden = try await CaptureStreamProbe.capture(filter: filter, width: 480, height: 280, sourceRect: crop, movie: nil)
        overlay.orderFrontRegardless()
        try await Task.sleep(nanoseconds: 200_000_000)
        let shown = try await CaptureStreamProbe.capture(filter: filter, width: 480, height: 280, sourceRect: crop, movie: nil)
        overlay.close()
        try await Task.sleep(nanoseconds: 200_000_000)
        let closed = try await CaptureStreamProbe.capture(filter: filter, width: 480, height: 280, sourceRect: crop, movie: nil)
        return ["passed": hidden["allFramesShowBackground"] as? Bool == true &&
            shown["allFramesMasked"] as? Bool == true && closed["allFramesShowBackground"] as? Bool == true,
            "hidden": hidden, "shownAgain": shown, "closed": closed]
    }

    private static func waitForState(at directory: URL, fullscreen: Bool) async throws -> [String: Any] {
        for _ in 0..<120 {
            if let data = try? Data(contentsOf: directory.appendingPathComponent("state.json")),
               let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let error = state["commandReadError"] as? String, !error.isEmpty { throw ProbeError(message: "Synthetic source IPC failed: \(error)") }
                if state["failed"] as? Bool == true { throw ProbeError(message: "The separate synthetic app failed to enter fullscreen.") }
                if state["fullscreen"] as? Bool == fullscreen { return state }
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw ProbeError(message: "The separate synthetic app did not reach the requested window state.")
    }

    private struct ProbeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
#endif
