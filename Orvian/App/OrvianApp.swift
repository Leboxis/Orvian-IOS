import SwiftUI

@main
struct OrvianApp: App {
    @State private var session = SessionStore()
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    init() {
        BrowserPreferences.migrate()
    }

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
                .preferredColorScheme(appearance.colorScheme)
                .task {
                    await session.bootstrap()
                }
                .task {
                    await TemporaryFileSweeper.sweep()
                }
        }
    }
}
