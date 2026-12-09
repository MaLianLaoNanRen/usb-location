import SwiftUI

@main
struct USBLocationApp: App {
    var body: some Scene {
        WindowGroup("USB 定位") {
            LocationView()
        }
        .defaultSize(width: 1000, height: 650)
        .windowResizability(.contentMinSize)
    }
}
