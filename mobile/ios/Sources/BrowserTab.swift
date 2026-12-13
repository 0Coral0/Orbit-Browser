import Combine
import Foundation
import WebKit

final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    let temporary: Bool
    let webView: WKWebView

    @Published var url: URL?
    @Published var title = "New tab"
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published private(set) var isDesktopSite = false

    private let onOpenURL: (URL) -> Void
    private let onExternalURL: (URL) -> Void
    private let onNavigation: () -> Void
    private var titleObserver: NSKeyValueObservation?
    private var progressObserver: NSKeyValueObservation?
    private let desktopAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15 OrbitDesktop"

    init(url: URL?, temporary: Bool, onOpenURL: @escaping (URL) -> Void, onExternalURL: @escaping (URL) -> Void, onNavigation: @escaping () -> Void) {
        self.temporary = temporary
        self.onOpenURL = onOpenURL
        self.onExternalURL = onExternalURL
        self.onNavigation = onNavigation

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = temporary ? .nonPersistent() : .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = true
        webView.backgroundColor = .white
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        if let url { load(url) }
        titleObserver = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            guard let title = webView.title, !title.isEmpty else { return }
            self?.title = title
        }
        progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            self?.progress = webView.estimatedProgress
            self?.isLoading = webView.isLoading
        }
    }

    deinit { invalidate() }

    func invalidate() {
        titleObserver?.invalidate()
        progressObserver?.invalidate()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
    }

    func load(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
        self.url = url
        webView.load(URLRequest(url: url))
    }

    func showHome() {
        url = nil
        isLoading = false
        progress = 0
        webView.stopLoading()
        onNavigation()
    }

    func toggleDesktopSite() {
        webView.customUserAgent = isDesktopSite ? nil : desktopAgent
        isDesktopSite.toggle()
        webView.reload()
    }

    func find(_ text: String) {
        webView.evaluateJavaScript("window.find(\(javascriptString(text)))")
    }

    private func javascriptString(_ value: String) -> String {
        if let data = try? JSONEncoder().encode(value), let text = String(data: data, encoding: .utf8) { return text }
        return "\"\""
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if navigationAction.targetFrame == nil, scheme == "http" || scheme == "https" {
            onOpenURL(url)
            decisionHandler(.cancel)
            return
        }
        if scheme == "http" || scheme == "https" || url.absoluteString == "about:blank" {
            decisionHandler(.allow)
        } else {
            onExternalURL(url)
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        url = webView.url ?? url
        isLoading = false
        onNavigation()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        url = webView.url ?? url
        onNavigation()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        url = webView.url ?? url
        onNavigation()
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { onOpenURL(url) }
        return nil
    }
}
