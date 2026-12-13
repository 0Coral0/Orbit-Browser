import SwiftUI

@main
struct OrbitMobileApp: App {
    @StateObject private var browser = BrowserStore()

    var body: some Scene {
        WindowGroup {
            BrowserScreen()
                .environmentObject(browser)
                .tint(Color(red: 0.49, green: 0.55, blue: 1.0))
        }
    }
}
