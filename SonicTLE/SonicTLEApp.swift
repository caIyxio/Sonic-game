import SwiftUI

@main
struct SonicTLEApp: App {
    var body: some Scene {
        WindowGroup {
            LaunchSequenceView()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}
