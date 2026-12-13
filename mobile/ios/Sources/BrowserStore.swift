import Foundation
import WebKit

struct OrbitViewport: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var innerWidth: Double
    var innerHeight: Double
}

final class BrowserStore: ObservableObject {
    @Published private(set) var pages: [Int: BrowserTab] = [:]
    @Published private(set) var activePageID: Int?
    @Published private(set) var viewport: OrbitViewport?

    let chromeWebView: WKWebView
    private let chromeHandler = OrbitChromeMessageHandler()
    private let pageHandler = OrbitPageMessageHandler()
    private let stateKey = "orbit.desktop.state.v1"

    init() {
        chromeWebView = Self.makeChromeWebView(handler: chromeHandler)
        chromeHandler.store = self
        pageHandler.store = self
        loadChrome()
    }

    private static func makeChromeWebView(handler: OrbitChromeMessageHandler) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(handler, name: "orbitChrome")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = true
        webView.backgroundColor = UIColor(red: 0.078, green: 0.102, blue: 0.227, alpha: 1)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        return webView
    }

    private func loadChrome() {
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html"),
              var html = try? String(contentsOf: url, encoding: .utf8) else { return }
        let saved = UserDefaults.standard.string(forKey: stateKey) ?? "{}"
        let inject = """
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <style>
        #winctl,.rz{display:none!important}
        #tabs{overflow:hidden}
        #orbit-tabs{display:flex;align-items:flex-end;gap:4px;flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}
        #orbit-tabs::-webkit-scrollbar{display:none}
        @media (max-width:640px){:root{--tabw:132px}#bar{padding:0 8px;gap:4px}.nav{width:36px;height:36px}#addr{height:36px;border-radius:18px}.pwrap{grid-template-columns:1fr}.pnav{flex-direction:row;align-items:center;padding:10px 12px;gap:6px;overflow-x:auto}.pnav h2{display:none}.pnav .grow{display:none}.pbody{padding:18px 16px 48px}#solar{scale:.72}#home{gap:12px}.homelogo{width:120px;height:120px}.hello h1{font-size:25px}}
        </style>
        <script>window.__state = \(javascriptSafeJSON(saved));</script>
        <script>
        window.ipc = { postMessage: function(message) { try { window.webkit.messageHandlers.orbitChrome.postMessage(message); } catch (e) {} } };
        (function(){function report(){var el=document.getElementById('view');if(!el)return;var r=el.getBoundingClientRect();window.ipc.postMessage(JSON.stringify({t:'viewport',x:r.left,y:r.top,w:r.width,h:r.height,iw:window.innerWidth,ih:window.innerHeight}));}
        function wrapTabs(){var strip=document.getElementById('tabs');if(!strip||document.getElementById('orbit-tabs'))return;var wrap=document.createElement('div');wrap.id='orbit-tabs';strip.insertBefore(wrap,strip.firstChild);function park(){Array.prototype.slice.call(strip.querySelectorAll(':scope > .tab')).forEach(function(el){wrap.appendChild(el);});}park();new MutationObserver(park).observe(strip,{childList:true});}
        window.addEventListener('DOMContentLoaded',function(){wrapTabs();report();var el=document.getElementById('view');if(el&&window.ResizeObserver)new ResizeObserver(report).observe(el);});
        window.addEventListener('resize',report);
        })();
        </script>
        """
        html = html.replacingOccurrences(of: "<head>", with: "<head>" + inject)
        chromeWebView.loadHTMLString(html, baseURL: URL(string: "https://orbit.local/"))
    }

    func handleChromeMessage(_ body: String) {
        guard let data = body.data(using: .utf8),
              let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = message["t"] as? String else { return }
        switch type {
        case "save":
            if let json = message["json"] as? String {
                UserDefaults.standard.set(json, forKey: stateKey)
            }
        case "new":
            if let id = intValue(message["id"]) { addPage(id: id) }
        case "nav":
            if let id = intValue(message["id"]), let urlText = message["url"] as? String, let url = URL(string: urlText), isWebURL(url) {
                pages[id]?.webView.load(URLRequest(url: url))
            }
        case "close":
            if let id = intValue(message["id"]) { closePage(id: id) }
        case "view":
            if let id = intValue(message["id"]) { activePageID = id }
            else { activePageID = nil }
        case "back":
            if let id = intValue(message["id"]) { pages[id]?.webView.evaluateJavaScript("history.back()") }
        case "forward":
            if let id = intValue(message["id"]) { pages[id]?.webView.evaluateJavaScript("history.forward()") }
        case "reload":
            if let id = intValue(message["id"]) { pages[id]?.webView.evaluateJavaScript("location.reload()") }
        case "viewport":
            viewport = OrbitViewport(
                x: doubleValue(message["x"]),
                y: doubleValue(message["y"]),
                width: doubleValue(message["w"]),
                height: doubleValue(message["h"]),
                innerWidth: doubleValue(message["iw"]),
                innerHeight: doubleValue(message["ih"])
            )
        default:
            break
        }
    }

    func handlePageMessage(webView: WKWebView, body: String) {
        guard let id = pages.first(where: { $0.value.webView === webView })?.key,
              let data = body.data(using: .utf8),
              let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              message["t"] as? String == "meta" else { return }
        var fields: [String: Any] = [:]
        if let title = message["title"] as? String { fields["title"] = title }
        if let icon = message["icon"] as? String { fields["icon"] = icon }
        if let url = message["url"] as? String { fields["url"] = url }
        sendOrbit("meta", id: id, argument: fields)
    }

    private func addPage(id: Int) {
        guard id > 0, pages[id] == nil else { return }
        let tab = BrowserTab(
            id: id,
            pageHandler: pageHandler,
            onLoad: { [weak self] started, url in self?.sendLoad(id: id, started: started, url: url) },
            onMeta: { [weak self] fields in self?.sendOrbit("meta", id: id, argument: fields) },
            onOpenURL: { [weak self] url in self?.sendOpen(url: url) },
            onExternalURL: { [weak self] url in self?.openExternal(url) }
        )
        pages[id] = tab
    }

    private func closePage(id: Int) {
        guard let tab = pages.removeValue(forKey: id) else { return }
        tab.invalidate()
        if activePageID == id { activePageID = nil }
    }

    private func sendLoad(id: Int, started: Bool, url: URL?) {
        chromeWebView.evaluateJavaScript("window.orbit && window.orbit.load(\(id),\(started),\(javascriptString(url?.absoluteString ?? "")))")
    }

    private func sendOrbit(_ function: String, id: Int, argument: Any) {
        var json = "null"
        if let data = try? JSONSerialization.data(withJSONObject: argument, options: []), let text = String(data: data, encoding: .utf8) {
            json = text
        }
        chromeWebView.evaluateJavaScript("window.orbit && window.orbit.\(function)(\(id),\(json))")
    }

    private func sendOpen(url: URL) {
        chromeWebView.evaluateJavaScript("window.orbit && window.orbit.open(\(javascriptString(url.absoluteString)))")
    }

    private func openExternal(_ url: URL) {
        DispatchQueue.main.async { UIApplication.shared.open(url) }
    }

    private func isWebURL(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") || url.absoluteString == "about:blank"
    }

    private func intValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? Double { return Int(number) }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }

    private func doubleValue(_ value: Any?) -> Double {
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        if let number = value as? NSNumber { return number.doubleValue }
        return 0
    }

    private func javascriptString(_ value: String) -> String {
        if let data = try? JSONEncoder().encode(value), let text = String(data: data, encoding: .utf8) { return text }
        return "\"\""
    }

    private func javascriptSafeJSON(_ value: String) -> String {
        value.replacingOccurrences(of: "</", with: "<\\/")
    }
}

final class OrbitChromeMessageHandler: NSObject, WKScriptMessageHandler {
    weak var store: BrowserStore?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "orbitChrome", let body = message.body as? String else { return }
        store?.handleChromeMessage(body)
    }
}

final class OrbitPageMessageHandler: NSObject, WKScriptMessageHandler {
    weak var store: BrowserStore?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "orbitPage", let webView = message.webView, let body = message.body as? String else { return }
        store?.handlePageMessage(webView: webView, body: body)
    }
}
