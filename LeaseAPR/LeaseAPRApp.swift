import SwiftUI

@main
struct LeaseAPRApp: App {
    init() {
        ReviewPrompt.recordLaunch()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
