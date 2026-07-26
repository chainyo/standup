import SwiftUI

@main
@MainActor
struct StandupApp: App {
    @StateObject private var reminders = ReminderController()

    var body: some Scene {
        MenuBarExtra("Standup", systemImage: "figure.stand") {
            StandupMenuView(reminders: reminders)
        }
        .menuBarExtraStyle(.window)
    }
}
