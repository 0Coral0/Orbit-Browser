import SwiftUI
import WebKit

struct BrowserScreen: View {
    @EnvironmentObject private var browser: BrowserStore
    @State private var address = ""
    @State private var showBookmarks = false
    @State private var showFind = false
    @State private var findText = ""
    @State private var showClearConfirmation = false

    var body: some View {
        ZStack {
            OrbitAtmosphere()
            VStack(spacing: 0) {
                controls
                if let tab = browser.selected, tab.isLoading {
                    ProgressView(value: tab.progress).tint(.cyan).padding(.horizontal, 16).padding(.bottom, 4)
                }
                tabs
                if let tab = browser.selected {
                    NativeWebView(tab: tab)
                        .id(tab.id)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.28), lineWidth: 1))
                        .shadow(color: .black.opacity(0.22), radius: 18, y: 10)
                        .padding(.horizontal, 10)
                        .onReceive(tab.$url) { address = $0.absoluteString }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "globe")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("No open pages")
                            .font(.title2.weight(.semibold))
                    }
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                bottomBar
            }
        }
        .onAppear { address = browser.selected?.url.absoluteString ?? "" }
        .onChange(of: browser.selectedID) { _ in address = browser.selected?.url.absoluteString ?? "" }
        .sheet(isPresented: $showBookmarks) { BookmarksSheet() }
        .alert("Clear browsing data?", isPresented: $showClearConfirmation) {
            Button("Clear", role: .destructive) {
                Task { await browser.clearBrowsingData() }
            }
            Button("Cancel", role: .cancel) { }
        } message: { Text("This removes saved session data, cookies, and website storage from normal tabs.") }
        .alert("Find in page", isPresented: $showFind) {
            TextField("Text", text: $findText)
            Button("Find") { browser.selected?.find(findText) }
            Button("Cancel", role: .cancel) { }
        }
    }

    private var controls: some View {
        OrbitGlassContainer {
            HStack(spacing: 8) {
                glassButton("chevron.backward", "Back") { browser.selected?.webView.goBack() }
                    .disabled(!(browser.selected?.webView.canGoBack ?? false))
                glassButton("chevron.forward", "Forward") { browser.selected?.webView.goForward() }
                    .disabled(!(browser.selected?.webView.canGoForward ?? false))
                glassButton("arrow.clockwise", "Reload") { browser.selected?.webView.reload() }
                TextField("Search or enter address", text: $address)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit { browser.load(address) }
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .orbitGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: .indigo.opacity(0.30))
                Menu {
                    Button("Bookmark this page", action: browser.addBookmark)
                    Button("Bookmarks") { showBookmarks = true }
                    Button("Find in page") { showFind = true }
                    Button("Request desktop site") { browser.selected?.toggleDesktopSite() }
                    if let url = browser.selected?.url { ShareLink(item: url) { Label("Share page", systemImage: "square.and.arrow.up") } }
                    Divider()
                    Button("Clear browsing data", role: .destructive) { showClearConfirmation = true }
                } label: { Image(systemName: "ellipsis") }
                .frame(width: 38, height: 38)
                .orbitGlass(in: Circle(), tint: .indigo.opacity(0.30))
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .foregroundStyle(.white)
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(browser.tabs) { tab in
                    HStack(spacing: 5) {
                        Button {
                            browser.selectedID = tab.id
                        } label: {
                            HStack(spacing: 5) {
                                if tab.temporary { Image(systemName: "eye.slash").font(.caption2) }
                                Text(tab.title).lineLimit(1).frame(maxWidth: 115)
                            }
                        }.buttonStyle(.plain)
                        Button { browser.close(tab) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain).accessibilityLabel("Close tab")
                    }
                    .font(.footnote).padding(.horizontal, 10).padding(.vertical, 8)
                    .orbitGlass(in: Capsule(), tint: tab.id == browser.selectedID ? .indigo.opacity(0.65) : .white.opacity(0.12))
                }
            }.padding(.horizontal, 12).padding(.bottom, 10)
        }
        .foregroundStyle(.white)
    }

    private var bottomBar: some View {
        HStack {
            Button { browser.newTab(temporary: false) } label: { Label("New", systemImage: "plus") }
            Spacer()
            Button { browser.newTab(temporary: true) } label: { Label("Temporary", systemImage: "eye.slash") }
            Spacer()
            Text("\(browser.tabs.count) tab\(browser.tabs.count == 1 ? "" : "s")").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .foregroundStyle(.white)
        .orbitGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: .cyan.opacity(0.20))
        .padding(.horizontal, 10).padding(.top, 10)
    }

    private func glassButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 38, height: 38) }
            .accessibilityLabel(label)
            .orbitGlass(in: Circle(), tint: .indigo.opacity(0.30))
    }
}

struct NativeWebView: UIViewRepresentable {
    @ObservedObject var tab: BrowserTab
    func makeUIView(context: Context) -> WKWebView { tab.webView }
    func updateUIView(_ uiView: WKWebView, context: Context) { }
}

private struct BookmarksSheet: View {
    @EnvironmentObject private var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if browser.bookmarks.isEmpty { Text("No bookmarks yet") }
                ForEach(browser.bookmarks, id: \.self) { url in
                    Button(url) { browser.load(url); dismiss() }.lineLimit(1)
                        .swipeActions { Button("Remove", role: .destructive) { browser.removeBookmark(url) } }
                }
            }
            .navigationTitle("Bookmarks")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
