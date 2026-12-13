import SwiftUI
import WebKit

struct BrowserScreen: View {
    @EnvironmentObject private var browser: BrowserStore

    var body: some View {
        BrowserContainerView(store: browser)
            .ignoresSafeArea()
    }
}

private struct BrowserContainerView: UIViewRepresentable {
    let store: BrowserStore

    func makeUIView(context: Context) -> OrbitBrowserContainerView {
        let view = OrbitBrowserContainerView()
        view.store = store
        view.sync()
        return view
    }

    func updateUIView(_ uiView: OrbitBrowserContainerView, context: Context) {
        uiView.store = store
        uiView.sync()
    }
}

final class OrbitBrowserContainerView: UIView {
    weak var store: BrowserStore?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.078, green: 0.102, blue: 0.227, alpha: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        sync()
    }

    func sync() {
        guard let store else { return }
        let chrome = store.chromeWebView
        if chrome.superview !== self {
            insertSubview(chrome, at: 0)
        } else {
            sendSubviewToBack(chrome)
        }
        chrome.frame = bounds

        for (id, tab) in store.pages {
            let webView = tab.webView
            if webView.superview !== self {
                addSubview(webView)
            }
            let visible = id == store.activePageID && store.viewport != nil
            webView.isHidden = !visible
            webView.frame = store.viewport.map { frame(for: $0) } ?? .zero
        }

        if let activeID = store.activePageID, let active = store.pages[activeID]?.webView {
            bringSubviewToFront(active)
        }
    }

    private func frame(for viewport: OrbitViewport) -> CGRect {
        let scaleX = viewport.innerWidth > 0 ? bounds.width / viewport.innerWidth : 1
        let scaleY = viewport.innerHeight > 0 ? bounds.height / viewport.innerHeight : 1
        return CGRect(
            x: viewport.x * scaleX,
            y: viewport.y * scaleY,
            width: max(1, viewport.width * scaleX),
            height: max(1, viewport.height * scaleY)
        )
    }
}
