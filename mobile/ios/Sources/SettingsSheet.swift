import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                        ForEach(Array(BrowserStore.themes.keys.sorted()), id: \.self) { key in
                            themeButton(key)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

                    HStack {
                        Text("Accent")
                        Spacer()
                        TextField("#7C8CFF", text: $browser.accent)
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .frame(maxWidth: 120)
                    }
                }

                Section("Search") {
                    Picker("Engine", selection: $browser.engine) {
                        ForEach(BrowserStore.engines.indices, id: \.self) { index in
                            let engine = BrowserStore.engines[index]
                            Text(engine.name).tag(engine.id)
                        }
                    }
                    if browser.engine == "custom" {
                        TextField("https://search.example.com/?q=%s", text: $browser.customEngine)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                }

                Section("General") {
                    TextField("Name for greetings", text: $browser.name)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.words)
                }

                Section {
                    Button("Clear browsing data", role: .destructive) { confirmClear = true }
                }
            }
            .scrollContentBackground(.hidden)
            .background(browser.palette.g2.ignoresSafeArea())
            .navigationTitle("Orbit Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Clear browsing data?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear data", role: .destructive) {
                    Task { await browser.clearBrowsingData(); browser.saveNow() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes cookies, cache, and saved session tabs.")
            }
        }
        .preferredColorScheme(browser.theme == "daylight" ? .light : .dark)
    }

    private func themeButton(_ key: String) -> some View {
        let palette = BrowserStore.themes[key] ?? browser.palette
        return Button {
            browser.theme = key
            browser.accent = ""
        } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(palette.ring)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().stroke(palette.mist.opacity(0.5), lineWidth: 1))
                Text(key.capitalized)
                    .font(.caption2)
                    .foregroundStyle(browser.palette.mist)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(browser.theme == key ? browser.palette.lift.opacity(0.9) : Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(browser.theme == key ? browser.palette.ring : Color.white.opacity(0.1), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }
}
