import SwiftUI

struct OrbitHomeView: View {
    @EnvironmentObject private var browser: BrowserStore
    @State private var address = ""

    private let picks: [(name: String, url: String)] = [
        ("YouTube", "https://www.youtube.com"),
        ("Twitch", "https://www.twitch.tv"),
        ("Roblox", "https://www.roblox.com"),
        ("Reddit", "https://www.reddit.com"),
        ("Wikipedia", "https://www.wikipedia.org"),
        ("GitHub", "https://github.com"),
        ("Spotify", "https://open.spotify.com"),
        ("Weather", "https://weather.com")
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                OrbitLogoView()
                    .padding(.bottom, -8)
                Text(greeting)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(browser.palette.mist)
                Text(Date().formatted(date: .complete, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(browser.palette.dim)
                searchField
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 12) {
                    ForEach(picks, id: \.name) { pick in
                        ShortcutTile(name: pick.name, url: pick.url)
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 5 ? "Burning the midnight oil" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        let name = browser.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? part : "\(part), \(name)"
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(browser.palette.dim)
            TextField("Search the web or type an address", text: $address)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .onSubmit { browser.load(address) }
                .foregroundStyle(browser.palette.mist)
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .orbitGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), tint: browser.palette.ring.opacity(0.35))
    }
}

private struct ShortcutTile: View {
    let name: String
    let url: String
    @EnvironmentObject private var browser: BrowserStore

    var body: some View {
        Button {
            browser.load(url)
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
                    Text(name.prefix(1).uppercased())
                        .font(.title2.weight(.bold))
                        .foregroundStyle(browser.palette.mist)
                }
                .frame(width: 58, height: 58)
                Text(name)
                    .font(.caption)
                    .foregroundStyle(browser.palette.mist)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }
}
