import SwiftUI

@main
struct BinoApp: App {
    @State private var settings = AppSettings()

    init() { Typography.styleSystemBars() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .environment(settings)
        }
    }
}
