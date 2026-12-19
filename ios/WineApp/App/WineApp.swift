import SwiftUI

@main
struct WineApp: App {
    @State private var session = AppSession()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppFont.applyNavigationBarTitles()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(session)
                .tint(Theme.accent)
                // Phase 13.2 WI-2: two phones, one cellar.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { session.refreshOnForeground() }
                }
        }
    }
}
