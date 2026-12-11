import SwiftUI

@main
@MainActor
struct WineVisionIOSApp: App {
    @UIApplicationDelegateAdaptor(WineVisionApplicationDelegate.self) private var applicationDelegate
    var body: some Scene {
        WindowGroup { IOSLauncherView() }
    }
}
