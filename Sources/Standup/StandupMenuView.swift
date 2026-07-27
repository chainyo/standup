import AppKit
import SwiftUI

struct StandupMenuView: View {
    @ObservedObject var reminders: ReminderController
    @State private var selectedMinutes: Int

    init(reminders: ReminderController) {
        self.reminders = reminders
        _selectedMinutes = State(initialValue: reminders.intervalMinutes)
    }

    var body: some View {
        VStack(spacing: 14) {
            header

            MinuteDial(minutes: $selectedMinutes) { minutes in
                reminders.updateInterval(to: minutes)
            }

            VStack(spacing: 3) {
                Text(reminders.isSleeping ? "Timer paused" : "Next reminder")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)

                Text(reminders.remainingText)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }

            Divider()

            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)

                permissionStatus

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 320)
        .background {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.95, blue: 1.00).opacity(0.45),
                    Color(red: 1.00, green: 0.97, blue: 0.91).opacity(0.30)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .onReceive(reminders.$intervalMinutes) { minutes in
            selectedMinutes = minutes
        }
        .onAppear {
            reminders.refreshNotificationPermission()
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Standup")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Text("Choose your reminder interval")
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "bell.badge.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.48, green: 0.40, blue: 0.98),
                            Color(red: 0.98, green: 0.52, blue: 0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }

    private var statusColor: Color {
        switch reminders.permission {
        case .checking:
            return .yellow
        case .allowed:
            return .green
        case .needsSettings:
            return .orange
        case .denied, .unavailable:
            return .red
        }
    }

    @ViewBuilder
    private var permissionStatus: some View {
        switch reminders.permission {
        case .denied:
            Button("Enable notifications") {
                reminders.openNotificationSettings()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.red)
        case .needsSettings:
            Button("Enable alerts & sound") {
                reminders.openNotificationSettings()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.orange)
        case .checking, .allowed, .unavailable:
            Text(reminders.permission.label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }
}
