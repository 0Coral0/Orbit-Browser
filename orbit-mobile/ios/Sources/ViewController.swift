import UIKit
import WebKit

/// Orbit for iPhone and iPad. Layers, bottom to top:
///   1. the Orbit UI (mobile.html, or the welcome page on first run) in a WKWebView
///   2. one WKWebView per planet (tab), full screen, with its scroll area inset so content can scroll clear of the bar
///   3. the floating Liquid Glass toolbar (GlassBar)
/// The same UI files that run on Windows and Android are loaded from the app bundle.
final class ViewController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private var chrome: WKWebView!
    private var pages: [Int: WKWebView] = [:]
    private let bar = GlassBar()
    private var welcomeMode = false
    private var barTotal: CGFloat = 70
    private let iconJS = "(function(){var l=document.querySelector('link[rel~=icon]');return l?l.href:location.origin+'/favicon.ico'})()"

    // ---------- files ----------
    private var stateURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }
    private func readState() -> [String: Any] {
        guard let d = try? Data(contentsOf: stateURL), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
    private func writeState(_ o: [String: Any]) {
        if let d = try? JSONSerialization.data(withJSONObject: o) { try? d.write(to: stateURL, options: .atomic) }
    }
    private func setupDone() -> Bool { ((readState()["S"] as? [String: Any])?["setup"] as? Bool) ?? false }
    private func res(_ dir: String, _ name: String, _ ext: String) -> String {
        guard let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: dir),
              let s = try? String(contentsOf: u, encoding: .utf8) else { return "" }
        return s
    }
    private func q(_ s: String) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: [s]), let j = String(data: d, encoding: .utf8) else { return "\"\"" }
        return String(j.dropFirst().dropLast())
    }
    private func toChrome(_ js: String) { chrome.evaluateJavaScript(js, completionHandler: nil) }

    // ---------- lifecycle ----------
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: "#141a24")

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(WeakHandler(self), name: "ipc") // only Orbit's own UI can talk to the app
        chrome = WKWebView(frame: view.bounds, configuration: cfg)
        chrome.scrollView.contentInsetAdjustmentBehavior = .never
        chrome.scrollView.bounces = false
        chrome.isOpaque = false
        chrome.backgroundColor = .clear
        chrome.scrollView.backgroundColor = .clear
        chrome.navigationDelegate = self
        chrome.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(chrome)

        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.onTap = { [weak self] name in self?.toChrome("window.orbit&&orbit.tap('\(name)')") }
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -6),
            bar.heightAnchor.constraint(equalToConstant: 56)
        ])
        loadChrome(welcome: !setupDone())
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        barTotal = view.safeAreaInsets.bottom + 6 + 56 + 8
        pages.values.forEach(layoutPage)
        toChrome("window.orbit&&orbit.insets&&orbit.insets(\(Int(view.safeAreaInsets.top)),\(Int(barTotal)))")
    }

    // pages fill the safe area; their scroll area is inset at the bottom so the last line can scroll above the bar
    private func layoutPage(_ w: WKWebView) {
        let s = view.safeAreaInsets
        w.frame = CGRect(x: s.left, y: s.top, width: view.bounds.width - s.left - s.right, height: view.bounds.height - s.top)
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.scrollView.contentInset.bottom = barTotal
        w.scrollView.verticalScrollIndicatorInsets.bottom = barTotal
    }

    // ---------- the Orbit UI ----------
    private func loadChrome(welcome: Bool) {
        welcomeMode = welcome
        clearPages()
        bar.isHidden = welcome
        var html = welcome ? res("ui", "welcome", "html") : res("web", "mobile", "html")
        html = html.replacingOccurrences(of: "/*SHARED_CSS*/", with: res("ui", "shared", "css"))
                   .replacingOccurrences(of: "/*SHARED_JS*/", with: res("ui", "shared", "js") + "\n" + res("ui", "sync", "js"))
        if welcome { html = html.replacingOccurrences(of: "</head>", with: "<style>\(res("web", "welcome-mobile", "css"))</style></head>") }
        let obj = readState()
        let stateJSON = (try? JSONSerialization.data(withJSONObject: obj)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let state = stateJSON.replacingOccurrences(of: "</", with: "<\\/")
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        let shim = "<script>window.__platform='ios';window.__device='\(device)';window.ipc={postMessage:function(s){window.webkit.messageHandlers.ipc.postMessage(s)}};window.__state=\(state);</script>"
        if let r = html.range(of: "<head>") { html.replaceSubrange(r, with: "<head>" + shim) }
        chrome.loadHTMLString(html, baseURL: URL(string: "https://orbit.local/"))
    }

    private func clearPages() {
        pages.values.forEach { $0.removeFromSuperview() }
        pages.removeAll()
    }

    // ---------- planets ----------
    private func newPage(_ id: Int) {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1"
        let w = WKWebView(frame: view.bounds, configuration: cfg)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true
        w.isHidden = true
        w.tag = id
        view.insertSubview(w, belowSubview: bar)
        layoutPage(w)
        pages[id] = w
    }

    private func showPage(_ id: Int?) {
        for (pid, w) in pages { w.isHidden = (pid != id) }
    }

    // ---------- messages from the UI ----------
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let s = message.body as? String, let data = s.data(using: .utf8),
              let v = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let t = v["t"] as? String else { return }
        let id = v["id"] as? Int ?? 0
        switch t {
        case "save":
            if let j = v["json"] as? String, let d = j.data(using: .utf8), (try? JSONSerialization.jsonObject(with: d)) != nil { try? d.write(to: stateURL, options: .atomic) }
        case "finish":
            var st = readState()
            var s2 = st["S"] as? [String: Any] ?? [:]
            if let patch = (v["state"] as? [String: Any])?["S"] as? [String: Any] { for (k, val) in patch { s2[k] = val } }
            st["S"] = s2
            writeState(st)
            loadChrome(welcome: false)
        case "welcome": loadChrome(welcome: true)
        case "new": newPage(id)
        case "nav": if let u = v["url"] as? String, let url = URL(string: u) { pages[id]?.load(URLRequest(url: url)) }
        case "close": pages[id]?.removeFromSuperview(); pages.removeValue(forKey: id)
        case "view": showPage(v["id"] as? Int)
        case "back": if let w = pages[id] { if w.canGoBack { w.goBack() } else { toChrome("orbit.cantGoBack()") } }
        case "forward": pages[id]?.goForward()
        case "reload": pages[id]?.reload()
        case "bar": bar.apply(v)
        case "flash": bar.flash(v["text"] as? String ?? "")
        case "theme": applyTheme(v)
        case "clear": WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        case "share":
            if let u = v["url"] as? String, let url = URL(string: u) {
                let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                vc.popoverPresentationController?.sourceView = bar
                present(vc, animated: true)
            }
        default: break
        }
    }

    private func applyTheme(_ v: [String: Any]) {
        view.backgroundColor = UIColor(hex: v["top"] as? String ?? "#141a24")
        overrideUserInterfaceStyle = (v["dark"] as? Bool ?? true) ? .dark : .light
        bar.theme(mist: UIColor(hex: v["mist"] as? String ?? "#ebeef4"), tint: UIColor(hex: v["tint"] as? String ?? "#e9a23b"))
    }

    // ---------- navigation ----------
    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if w === chrome { decisionHandler(action.navigationType == .other ? .allow : .cancel); return }
        if let u = action.request.url, let s = u.scheme?.lowercased(), !["http", "https", "about", "data", "blob", "javascript"].contains(s) {
            UIApplication.shared.open(u)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) {
        guard w !== chrome else { return }
        toChrome("orbit.load(\(w.tag),true,\(q(w.url?.absoluteString ?? "")))")
    }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) {
        guard w !== chrome else { return }
        toChrome("orbit.meta(\(w.tag),{url:\(q(w.url?.absoluteString ?? "")),title:\(q(w.title ?? ""))})")
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        if w === chrome { viewDidLayoutSubviews(); return }
        finished(w)
        w.evaluateJavaScript(iconJS) { [weak self] r, _ in
            if let s = r as? String, let self = self { self.toChrome("orbit.meta(\(w.tag),{icon:\(self.q(s))})") }
        }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { if w !== chrome { finished(w) } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { if w !== chrome { finished(w) } }
    private func finished(_ w: WKWebView) {
        toChrome("orbit.meta(\(w.tag),{title:\(q(w.title ?? ""))})")
        toChrome("orbit.load(\(w.tag),false,\(q(w.url?.absoluteString ?? "")))")
    }

    // links that ask for a new window open as a new planet
    func webView(_ w: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = action.request.url { toChrome("orbit.open(\(q(u.absoluteString)))") }
        return nil
    }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }
}

/// keeps the WKUserContentController from holding the view controller alive
final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex
        if s.hasPrefix("#") { s.removeFirst() }
        var n: UInt64 = 0
        Scanner(string: s).scanHexInt64(&n)
        self.init(red: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
    }
}
