import SwiftUI

struct BookmarksSheet: View {
    @EnvironmentObject private var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if browser.bookmarks.isEmpty {
                    Text("No bookmarks yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(browser.bookmarks, id: \.self) { url in
                        Button {
                            browser.load(url)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(URL(string: url)?.host ?? url)
                                    .font(.headline)
                                    .foregroundStyle(browser.palette.mist)
                                Text(url)
                                    .font(.caption)
                                    .foregroundStyle(browser.palette.dim)
                                    .lineLimit(1)
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { browser.removeBookmark(url) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(browser.palette.g2.ignoresSafeArea())
            .navigationTitle("Bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(browser.theme == "daylight" ? .light : .dark)
    }
}
