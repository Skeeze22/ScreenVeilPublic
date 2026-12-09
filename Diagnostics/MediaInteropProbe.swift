#if DEBUG
import AppKit
import SwiftUI
import WebKit

@MainActor
enum MediaInteropProbe {
    static func run() async -> [String: Bool] {
        var checks: [String: Bool] = [:]
        let view = RecordingWebView()
        var failure: WebLoadFailure?
        let coordinator = WebView.Coordinator(errorMessage: Binding(get: { failure }, set: { failure = $0 }))
        view.navigationDelegate = coordinator
        let first = URL(string: "about:blank#first")!
        let second = URL(string: "about:blank#second")!
        coordinator.load(first, in: view)
        let oldNavigation = coordinator.navigation
        for _ in 0..<5 { coordinator.load(first, in: view) }
        checks["webSameURLDoesNotReload"] = view.requests == [first]
        coordinator.load(second, in: view)
        checks["webNewURLLoadsOnce"] = view.requests == [first, second]
        coordinator.webView(view, didFailProvisionalNavigation: oldNavigation, withError: URLError(.cannotConnectToHost))
        checks["webLateFailureIgnored"] = failure == nil
        coordinator.webView(view, didFailProvisionalNavigation: coordinator.navigation, withError: URLError(.cannotConnectToHost))
        checks["webCurrentFailureReported"] = failure?.url == second
        view.stopLoading(); view.navigationDelegate = nil
        let playback = VideoPlaybackController()
        playback.load(path: "/tmp/ScreenVeil-missing-\(UUID()).mp4")
        checks["videoMissingFileReported"] = playback.error != nil && playback.player.currentItem == nil
        playback.stop()
        checks["videoStopReleasesItem"] = playback.player.currentItem == nil && playback.player.rate == 0
        return checks
    }
}

/// Проверка WKWebView, coordinator и delegate
@MainActor
private final class RecordingWebView: WKWebView {
    var requests: [URL] = []
    override func load(_ request: URLRequest) -> WKNavigation? {
        if let url = request.url { requests.append(url) }
        return super.loadHTMLString("<html><body>ScreenVeil test</body></html>", baseURL: nil)
    }
}
#endif
