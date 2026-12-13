import SwiftUI
import UIKit
import WebKit

struct BrowserScreen: View {
    @EnvironmentObject private var browser: BrowserStore
    @State private var address = ""
    @State private var showBookmarks = false
    @State private var showSettings = false
    @State private var showFind = false
    @State private var findText = ""
    @State private var confirmClear = false
    @State private var shareURL: URL?
    @State private var showShare = false

    private var palette: OrbitPalette { browser.palette }

    var body: some View {
        ZStack {
            OrbitBackground(palette: palette)
            VStack(spacing: 0) {
                topTabs
                content
                bottomBar
            }
        }
        .preferredColorScheme(browser.theme == "daylight" ? .light : .dark)
        .onAppear(perform: syncAddress)
        .onChange(of: browser.selectedID) { _ in syncAddress() }
        .sheet(isPresented: $showBookmarks) { BookmarksSheet() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .sheet(isPresented: $showShare) { ShareSheet(items: shareURL.map { [$0] } ?? []) }
        .alert("Find in page", isPresented: $showFind) {
            TextField("Find on page", text: $findText)
            Button("Find") { browser.selected?.find(findText) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Clear browsing data?", isPresented: $confirmClear) {
            Button("Clear data", role: .destructive) {
                Task { await browser.clearBrowsingData(); browser.saveNow() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes cookies, cache, and saved session tabs.")
        }
    }

    private var topTabs: some View {
        HStack(spacing: 10) {
            OrbitLogoView(size: 36)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(browser.tabs) { tab in
                        TabPill(tab: tab, selected: tab.id == browser.selectedID) {
                            browser.selectedID = tab.id
                        } onClose: {
                            browser.close(tab)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            Button { browser.newTab() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.mist)
                    .frame(width: 38, height: 38)
                    .orbitGlass(in: Circle(), tint: palette.ring.opacity(0.35))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var content: some View {
        if let tab = browser.selected {
            SelectedPage(tab: tab, address: $address)
        } else {
            OrbitHomeView()
        }
    }

    private var bottomBar: some View {
        OrbitGlassContainer {
            HStack(spacing: 8) {
                glassButton("chevron.left", enabled: browser.selected?.webView.canGoBack() == true) {
                    browser.selected?.webView.goBack()
                }
                glassButton("chevron.right", enabled: browser.selected?.webView.canGoForward() == true) {
                    browser.selected?.webView.goForward()
                }
                glassButton("arrow.clockwise") {
                    browser.selected?.webView.reload()
                }

                TextField("Search or enter address", text: $address)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit { browser.load(address) }
                    .foregroundStyle(palette.mist)
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .orbitGlass(in: RoundedRectangle(cornerRadius: 21, style: .continuous), tint: palette.lift.opacity(0.55))

                Menu {
                    Button { browser.newTab() } label: { Label("New Tab", systemImage: "plus") }
                    Button { browser.newTab(temporary: true) } label: { Label("New Private Tab", systemImage: "eye.slash") }
                    Button { browser.addBookmark() } label: { Label("Bookmark Page", systemImage: "bookmark") }
                    Button { showBookmarks = true } label: { Label("Bookmarks", systemImage: "bookmarks") }
                    Button { showFind = true } label: { Label("Find in Page", systemImage: "magnifyingglass") }
                    Button { browser.selected?.toggleDesktopSite() } label: { Label("Request Desktop Site", systemImage: "desktopcomputer") }
                    if let url = browser.selected?.url {
                        Button { shareURL = url; showShare = true } label: { Label("Share Page", systemImage: "square.and.arrow.up") }
                    }
                    Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                    Button(role: .destructive) { confirmClear = true } label: { Label("Clear Browsing Data", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.mist)
                        .frame(width: 42, height: 42)
                        .orbitGlass(in: Circle(), tint: palette.sun.opacity(0.25))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .orbitGlass(in: RoundedRectangle(cornerRadius: 30, style: .continuous), tint: palette.ring.opacity(0.24))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private func glassButton(_ systemName: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(enabled ? palette.mist : palette.dim)
                .frame(width: 42, height: 42)
                .orbitGlass(in: Circle(), tint: enabled ? palette.lift.opacity(0.6) : Color.white.opacity(0.06))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func syncAddress() {
        address = browser.selected?.url?.absoluteString ?? ""
    }
}

private struct OrbitBackground: View {
    let palette: OrbitPalette

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [palette.g1, palette.g2], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(palette.ring.opacity(0.20))
                    .frame(width: proxy.size.width * 0.95, height: proxy.size.width * 0.95)
                    .blur(radius: 70)
                    .offset(x: proxy.size.width * 0.35, y: -proxy.size.height * 0.35)
                Circle()
                    .fill(palette.sun.opacity(0.10))
                    .frame(width: proxy.size.width * 0.70, height: proxy.size.width * 0.70)
                    .blur(radius: 80)
                    .offset(x: -proxy.size.width * 0.40, y: proxy.size.height * 0.45)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct TabPill: View {
    @ObservedObject var tab: BrowserTab
    let selected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    @EnvironmentObject private var browser: BrowserStore

    private var palette: OrbitPalette { browser.palette }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                HStack(spacing: 5) {
                    if tab.temporary {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(tab.title)
                        .font(.caption)
                        .lineLimit(1)
                        .frame(maxWidth: 120)
                }
                .foregroundStyle(selected ? palette.mist : palette.dim)
            }
            .buttonStyle(.plain)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(palette.dim)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10)
        .padding(.trailing, 7)
        .frame(height: 34)
        .orbitGlass(in: Capsule(), tint: selected ? palette.ring.opacity(0.45) : Color.white.opacity(0.10))
    }
}

private struct SelectedPage: View {
    @ObservedObject var tab: BrowserTab
    @Binding var address: String
    @EnvironmentObject private var browser: BrowserStore

    var body: some View {
        ZStack(alignment: .top) {
            if let url = tab.url {
                NativeWebView(tab: tab)
                    .id(tab.id)
            } else {
                OrbitHomeView()
            }
            if tab.isLoading {
                ProgressView(value: tab.progress)
                    .progressViewStyle(.linear)
                    .tint(browser.palette.sun)
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
            }
        }
        .onReceive(tab.$url) { newURL in
            address = newURL?.absoluteString ?? ""
        }
    }
}

private struct NativeWebView: UIViewRepresentable {
    let tab: BrowserTab

    func makeUIView(context: Context) -> WKWebView { tab.webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
