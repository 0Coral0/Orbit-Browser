import Foundation
import UIKit
import WebKit

struct SavedTab: Codable {
    let url: String
}

final class BrowserStore: ObservableObject {
    @Published private(set) var tabs: [BrowserTab] = []
    @Published var selectedID: UUID?
    @Published private(set) var bookmarks: [String] = []

    let home = URL(string: "https://www.google.com")!
    private let sessionKey = "orbit.session.v1"
    private let bookmarkKey = "orbit.bookmarks.v1"

    init() {
        bookmarks = UserDefaults.standard.stringArray(forKey: bookmarkKey) ?? []
        let saved = (try? JSONDecoder().decode([SavedTab].self, from: UserDefaults.standard.data(forKey: sessionKey) ?? Data())) ?? []
        if saved.isEmpty {
            newTab(url: home, temporary: false)
        } else {
            for item in saved { newTab(url: URL(string: item.url) ?? home, temporary: false, select: false) }
            selectedID = tabs.first?.id
        }
    }

    var selected: BrowserTab? { tabs.first { $0.id == selectedID } }

    func newTab(url: URL? = nil, temporary: Bool, select: Bool = true) {
        let tab = BrowserTab(
            url: url ?? home,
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
        if tabs.isEmpty { newTab(url: home, temporary: false) }
        else if selectedID == tab.id { selectedID = tabs[max(0, index - 1)].id }
        persistSession()
    }

    func load(_ text: String) {
        guard let tab = selected else { return }
        tab.load(normalize(text))
    }

    func normalize(_ text: String) -> URL {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return home }
        if let url = URL(string: value), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" { return url }
        if !value.contains(" "), value.contains("."), let url = URL(string: "https://" + value) { return url }
        let query = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://www.google.com/search?q=" + query) ?? home
    }

    func addBookmark() {
        guard let url = selected?.url.absoluteString, !bookmarks.contains(url) else { return }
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
        let saved = tabs.filter { !$0.temporary }.map { SavedTab(url: $0.url.absoluteString) }
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: sessionKey) }
    }

    private func persistBookmarks() { UserDefaults.standard.set(bookmarks, forKey: bookmarkKey) }

    private func open(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { openExternal(url); return }
        newTab(url: url, temporary: false)
    }

    private func openExternal(_ url: URL) {
        DispatchQueue.main.async { UIApplication.shared.open(url) }
    }
}
