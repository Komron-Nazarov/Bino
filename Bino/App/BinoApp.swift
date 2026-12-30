import SwiftUI

@main
struct BinoApp: App {
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .environment(settings)
        }
    }
}
