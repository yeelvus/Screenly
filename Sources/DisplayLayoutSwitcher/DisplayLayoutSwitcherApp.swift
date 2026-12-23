import SwiftUI

@main
struct DisplayLayoutSwitcherApp: App {
    @StateObject private var manager = DisplayManager()

    var body: some Scene {
        MenuBarExtra("Screenly", systemImage: "display.2") {
            PopoverContentView(manager: manager)
        }
        .menuBarExtraStyle(.window)
    }
}
