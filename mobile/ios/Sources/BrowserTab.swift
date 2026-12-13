import Foundation
import WebKit

final class BrowserTab: NSObject, WKNavigationDelegate, WKUIDelegate {
    let id: Int
    let webView: WKWebView
    private let onLoad: (Bool, URL?) -> Void
    private let onMeta: ([String: Any]) -> Void
    private let onOpenURL: (URL) -> Void
    private let onExternalURL: (URL) -> Void
    private var titleObserver: NSKeyValueObservation?
    private var lastTitle = ""
    private var lastURL: URL?

    init(
        id: Int,
        pageHandler: OrbitPageMessageHandler,
        onLoad: @escaping (Bool, URL?) -> Void,
        onMeta: @escaping ([String: Any]) -> Void,
        onOpenURL: @escaping (URL) -> Void,
        onExternalURL: @escaping (URL) -> Void
    ) {
        self.id = id
        self.onLoad = onLoad
        self.onMeta = onMeta
        self.onOpenURL = onOpenURL
        self.onExternalURL = onExternalURL

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(pageHandler, name: "orbitPage")
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.bridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))

        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = true
        webView.backgroundColor = .white
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        titleObserver = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            guard let title = webView.title, !title.isEmpty, title != self?.lastTitle else { return }
            self?.lastTitle = title
            self?.onMeta(["title": title])
        }
    }

    func invalidate() {
        titleObserver?.invalidate()
        titleObserver = nil
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
        webView.removeFromSuperview()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        lastURL = url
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
        onLoad(true, webView.url ?? lastURL)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        lastURL = webView.url ?? lastURL
        emitMeta()
        onLoad(false, lastURL)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onLoad(false, webView.url ?? lastURL)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        onLoad(false, webView.url ?? lastURL)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { onOpenURL(url) }
        return nil
    }

    private func emitMeta() {
        webView.evaluateJavaScript(Self.metaScript)
    }

    private static let bridgeScript = """
    window.ipc = { postMessage: function(message) { try { window.webkit.messageHandlers.orbitPage.postMessage(message); } catch (e) {} } };
    (() => {
      if (window.__orbit) return; window.__orbit = 1;
      const post = (o) => { try { window.ipc.postMessage(JSON.stringify(o)); } catch (e) {} };
      const icon = () => { const l = document.querySelector('link[rel~="icon"]'); return l ? l.href : location.origin + '/favicon.ico'; };
      const meta = () => post({ t: 'meta', url: location.href, icon: icon() });
      addEventListener('DOMContentLoaded', meta);
      addEventListener('load', meta);
      addEventListener('popstate', () => post({ t: 'meta', url: location.href }));
      for (const m of ['pushState', 'replaceState']) {
        const orig = history[m];
        history[m] = function () { const r = orig.apply(this, arguments); post({ t: 'meta', url: location.href }); return r; };
      }
    })();
    """

    private static let metaScript = """
    (function(){var l=document.querySelector('link[rel~="icon"]');var icon=l?l.href:location.origin+'/favicon.ico';window.ipc.postMessage(JSON.stringify({t:'meta',url:location.href,icon:icon}));})()
    """
}
