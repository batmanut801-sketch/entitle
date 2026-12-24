import SwiftUI

@main
struct EntitleApp: App {
    init() {
        AppPaths.setup()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        EntitleLog.log("App launch, version \(version) (build \(build))")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
        }
    }
}
