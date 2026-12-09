import SwiftUI
import WebKit

struct WebLoadFailure: Equatable { let url: URL; let message: String }

struct WebView: NSViewRepresentable {
    let url: URL
    @Binding var errorMessage: WebLoadFailure?

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView(); view.navigationDelegate = context.coordinator; return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.errorMessage = $errorMessage
        context.coordinator.load(url, in: view)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) { coordinator.navigation = nil; view.navigationDelegate = nil; view.stopLoading() }
    func makeCoordinator() -> Coordinator { Coordinator(errorMessage: $errorMessage) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedURL: URL?
        var navigation: WKNavigation?
        var errorMessage: Binding<WebLoadFailure?>
        init(errorMessage: Binding<WebLoadFailure?>) { self.errorMessage = errorMessage }
        func load(_ url: URL, in view: WKWebView) {
            guard loadedURL != url else { return }
            loadedURL = url
            navigation = view.load(URLRequest(url: url))
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            if let navigation, navigation === self.navigation { errorMessage.wrappedValue = nil }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let navigation, navigation === self.navigation { errorMessage.wrappedValue = nil }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(navigation, error) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(navigation, error) }
        private func failed(_ navigation: WKNavigation?, _ error: Error) {
            if let navigation, navigation === self.navigation, let url = loadedURL, (error as NSError).code != NSURLErrorCancelled { errorMessage.wrappedValue = WebLoadFailure(url: url, message: error.localizedDescription) }
        }
    }
}
