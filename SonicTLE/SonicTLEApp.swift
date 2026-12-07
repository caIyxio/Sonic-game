import SwiftUI
import UIKit

final class LandscapeAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        .landscape
    }
}

@main
struct SonicTLEApp: App {
    @UIApplicationDelegateAdaptor(LandscapeAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            LaunchSequenceView()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}
