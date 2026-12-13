import Foundation
import Combine
import WebKit

final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    let temporary: Bool
    let webView: WKWebView
    @Published var url: URL
    @Published var title = "New tab"
    @Published var progress = 0.0
    @Published var isLoading = false
    private let onOpenURL: (URL) -> Void
    private let onExternalURL: (URL) -> Void
    private let onNavigation: () -> Void
    private var progressObserver: NSKeyValueObservation?

    init(url: URL, temporary: Bool, onOpenURL: @escaping (URL) -> Void, onExternalURL: @escaping (URL) -> Void, onNavigation: @escaping () -> Void) {
        self.url = url
        self.temporary = temporary
        self.onOpenURL = onOpenURL
        self.onExternalURL = onExternalURL
        self.onNavigation = onNavigation
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = temporary ? .nonPersistent() : .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        self.webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async { self?.progress = webView.estimatedProgress }
        }
        load(url)
    }

    func load(_ url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { onExternalURL(url); return }
        self.url = url
        webView.load(URLRequest(url: url))
    }

    func toggleDesktopSite() {
        webView.customUserAgent = webView.customUserAgent == nil ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Safari/605.1.15" : nil
        webView.reload()
    }

    func find(_ text: String) {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
        webView.evaluateJavaScript("window.find('\\(escaped)', false, false, true, false, false, false)")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" { decisionHandler(.allow) }
        else { onExternalURL(url); decisionHandler(.cancel) }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { isLoading = true }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { sync(webView); isLoading = false }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { sync(webView); isLoading = false }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { sync(webView); isLoading = false }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { onOpenURL(url) }
        return nil
    }

    private func sync(_ view: WKWebView) {
        url = view.url ?? url
        title = view.title?.isEmpty == false ? view.title! : url.host ?? "New tab"
        onNavigation()
    }
}
