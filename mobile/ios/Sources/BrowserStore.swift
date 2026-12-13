import Foundation
import SwiftUI
import WebKit

struct SavedTab: Codable {
    let url: String
}

struct OrbitPalette {
    let ink: Color
    let dusk: Color
    let lift: Color
    let mist: Color
    let dim: Color
    let ring: Color
    let sun: Color
    let g1: Color
    let g2: Color
}

final class BrowserStore: ObservableObject {
    static let themes: [String: OrbitPalette] = [
        "midnight": OrbitPalette(ink: Color(red: 0.078, green: 0.102, blue: 0.227), dusk: Color(red: 0.137, green: 0.169, blue: 0.361), lift: Color(red: 0.188, green: 0.227, blue: 0.471), mist: Color(red: 0.910, green: 0.922, blue: 1.0), dim: Color(red: 0.604, green: 0.639, blue: 0.839), ring: Color(red: 0.486, green: 0.549, blue: 1.0), sun: Color(red: 1.0, green: 0.702, blue: 0.278), g1: Color(red: 0.110, green: 0.145, blue: 0.320), g2: Color(red: 0.063, green: 0.086, blue: 0.220)),
        "nebula": OrbitPalette(ink: Color(red: 0.102, green: 0.059, blue: 0.180), dusk: Color(red: 0.169, green: 0.102, blue: 0.302), lift: Color(red: 0.259, green: 0.157, blue: 0.431), mist: Color(red: 0.949, green: 0.914, blue: 1.0), dim: Color(red: 0.718, green: 0.624, blue: 0.890), ring: Color(red: 0.753, green: 0.518, blue: 0.988), sun: Color(red: 1.0, green: 0.620, blue: 0.796), g1: Color(red: 0.140, green: 0.080, blue: 0.260), g2: Color(red: 0.080, green: 0.050, blue: 0.180)),
        "aurora": OrbitPalette(ink: Color(red: 0.039, green: 0.118, blue: 0.145), dusk: Color(red: 0.067, green: 0.184, blue: 0.231), lift: Color(red: 0.106, green: 0.290, blue: 0.353), mist: Color(red: 0.886, green: 0.984, blue: 1.0), dim: Color(red: 0.525, green: 0.725, blue: 0.769), ring: Color(red: 0.176, green: 0.831, blue: 0.749), sun: Color(red: 0.639, green: 0.890, blue: 0.208), g1: Color(red: 0.060, green: 0.160, blue: 0.190), g2: Color(red: 0.040, green: 0.090, blue: 0.120)),
        "ember": OrbitPalette(ink: Color(red: 0.133, green: 0.067, blue: 0.055), dusk: Color(red: 0.224, green: 0.110, blue: 0.086), lift: Color(red: 0.349, green: 0.161, blue: 0.122), mist: Color(red: 1.0, green: 0.941, blue: 0.902), dim: Color(red: 0.820, green: 0.635, blue: 0.561), ring: Color(red: 0.984, green: 0.443, blue: 0.522), sun: Color(red: 0.984, green: 0.749, blue: 0.141), g1: Color(red: 0.190, green: 0.090, blue: 0.070), g2: Color(red: 0.110, green: 0.050, blue: 0.045)),
        "daylight": OrbitPalette(ink: Color(red: 0.933, green: 0.945, blue: 1.0), dusk: Color(red: 0.867, green: 0.890, blue: 0.984), lift: Color(red: 0.765, green: 0.800, blue: 0.953), mist: Color(red: 0.090, green: 0.118, blue: 0.302), dim: Color(red: 0.345, green: 0.384, blue: 0.561), ring: Color(red: 0.310, green: 0.388, blue: 1.0), sun: Color(red: 0.941, green: 0.549, blue: 0.0), g1: Color(red: 0.880, green: 0.900, blue: 0.990), g2: Color(red: 0.820, green: 0.850, blue: 0.960)),
        "mono": OrbitPalette(ink: Color(red: 0.063, green: 0.063, blue: 0.063), dusk: Color(red: 0.114, green: 0.114, blue: 0.114), lift: Color(red: 0.200, green: 0.200, blue: 0.200), mist: Color(red: 0.949, green: 0.949, blue: 0.949), dim: Color(red: 0.604, green: 0.604, blue: 0.604), ring: Color(red: 0.816, green: 0.816, blue: 0.816), sun: Color(red: 1.0, green: 1.0, blue: 1.0), g1: Color(red: 0.080, green: 0.080, blue: 0.080), g2: Color(red: 0.050, green: 0.050, blue: 0.050))
    ]

    static let engines: [(id: String, name: String, url: String)] = [
        ("duckduckgo", "DuckDuckGo", "https://duckduckgo.com/?q=%s"),
        ("google", "Google", "https://www.google.com/search?q=%s"),
        ("bing", "Bing", "https://www.bing.com/search?q=%s"),
        ("brave", "Brave Search", "https://search.brave.com/search?q=%s"),
        ("ecosia", "Ecosia", "https://www.ecosia.org/search?q=%s"),
        ("startpage", "Startpage", "https://www.startpage.com/do/search?q=%s")
    ]

    @Published private(set) var tabs: [BrowserTab] = []
    @Published var selectedID: UUID?
    @Published private(set) var bookmarks: [String] = []
    @Published var name = "" { didSet { persistSettings() } }
    @Published var theme = "midnight" { didSet { persistSettings() } }
    @Published var accent = "" { didSet { persistSettings() } }
    @Published var engine = "duckduckgo" { didSet { persistSettings() } }
    @Published var customEngine = "" { didSet { persistSettings() } }

    let home = URL(string: "https://www.google.com")!
    private let sessionKey = "orbit.session.v1"
    private let bookmarkKey = "orbit.bookmarks.v1"
    private let settingsKey = "orbit.settings.v1"

    init() {
        bookmarks = UserDefaults.standard.stringArray(forKey: bookmarkKey) ?? []
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode([String: String].self, from: data) {
            name = settings["name"] ?? ""
            theme = settings["theme"] ?? "midnight"
            accent = settings["accent"] ?? ""
            engine = settings["engine"] ?? "duckduckgo"
            customEngine = settings["customEngine"] ?? ""
        }
        let saved = (try? JSONDecoder().decode([SavedTab].self, from: UserDefaults.standard.data(forKey: sessionKey) ?? Data())) ?? []
        if saved.isEmpty {
            newTab(url: nil, temporary: false)
        } else {
            for item in saved { newTab(url: URL(string: item.url), temporary: false, select: false) }
            selectedID = tabs.first?.id
        }
    }

    var selected: BrowserTab? { tabs.first { $0.id == selectedID } }

    var palette: OrbitPalette {
        var value = BrowserStore.themes[theme] ?? BrowserStore.themes["midnight"]!
        if !accent.isEmpty, let color = Color(hex: accent) {
            value = OrbitPalette(ink: value.ink, dusk: value.dusk, lift: value.lift, mist: value.mist, dim: value.dim, ring: color, sun: value.sun, g1: value.g1, g2: value.g2)
        }
        return value
    }

    func newTab(url: URL? = nil, temporary: Bool = false, select: Bool = true) {
        let tab = BrowserTab(
            url: url,
            temporary: temporary,
            onOpenURL: { [weak self] link in self?.open(link) },
            onExternalURL: openExternal,
            onNavigation: { [weak self] in self?.persistSession() }
        )
        tabs.append(tab)
        if select { selectedID = tab.id }
        persistSession()
    }

    func close(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: index)
        tab.invalidate()
        if tabs.isEmpty { newTab(url: nil, temporary: false) }
        else if selectedID == tab.id { selectedID = tabs[max(0, index - 1)].id }
        persistSession()
    }

    func load(_ text: String) {
        guard let tab = selected, let url = normalize(text) else { selected?.showHome(); return }
        tab.load(url)
    }

    func normalize(_ text: String) -> URL? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        if let url = URL(string: value), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" { return url }
        if !value.contains(" "), value.contains("."), let url = URL(string: "https://" + value) { return url }
        if engine == "custom", customEngine.contains("%s"), let url = URL(string: customEngine.replacingOccurrences(of: "%s", with: value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) { return url }
        guard let template = BrowserStore.engines.first(where: { $0.id == engine })?.url ?? BrowserStore.engines[0].url else { return home }
        let query = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: template.replacingOccurrences(of: "%s", with: query)) ?? home
    }

    func addBookmark() {
        guard let url = selected?.url?.absoluteString, !bookmarks.contains(url) else { return }
        bookmarks.append(url)
        persistBookmarks()
    }

    func removeBookmark(_ url: String) {
        bookmarks.removeAll { $0 == url }
        persistBookmarks()
    }

    @MainActor
    func clearBrowsingData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
        UserDefaults.standard.removeObject(forKey: sessionKey)
    }

    func saveNow() { persistSession() }

    private func persistSession() {
        let saved = tabs.compactMap { tab -> SavedTab? in
            guard !tab.temporary, let url = tab.url else { return nil }
            return SavedTab(url: url.absoluteString)
        }
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: sessionKey) }
    }

    private func persistBookmarks() { UserDefaults.standard.set(bookmarks, forKey: bookmarkKey) }

    private func persistSettings() {
        let settings = ["name": name, "theme": theme, "accent": accent, "engine": engine, "customEngine": customEngine]
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: settingsKey) }
    }

    private func open(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { openExternal(url); return }
        newTab(url: url, temporary: false)
    }

    private func openExternal(_ url: URL) {
        DispatchQueue.main.async { UIApplication.shared.open(url) }
    }
}

extension Color {
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt64(value, radix: 16) else { return nil }
        self.init(red: Double((rgb >> 16) & 0xff) / 255, green: Double((rgb >> 8) & 0xff) / 255, blue: Double(rgb & 0xff) / 255)
    }
}
