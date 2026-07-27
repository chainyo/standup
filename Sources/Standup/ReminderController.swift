import AppKit
import Combine
import OSLog
import ServiceManagement
import UserNotifications

private let reminderNotificationIdentifierPrefix = "standup.reminder"

enum NotificationPermission: Equatable {
    case checking
    case allowed
    case needsSettings
    case denied
    case unavailable

    var label: String {
        switch self {
        case .checking:
            return "Checking notifications"
        case .allowed:
            return "Reminder active"
        case .needsSettings:
            return "Enable alerts & sound"
        case .denied:
            return "Notifications disabled"
        case .unavailable:
            return "Reminder unavailable"
        }
    }
}

private final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

@MainActor
final class ReminderController: ObservableObject {
    @Published private(set) var intervalMinutes: Int
    @Published private(set) var nextReminderDate: Date?
    @Published private(set) var remainingText = "Starting…"
    @Published private(set) var permission: NotificationPermission = .checking
    @Published private(set) var isSleeping = false

    private let notificationCenter = UNUserNotificationCenter.current()
    private let notificationPresenter = NotificationPresenter()
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.chainyo.standup",
        category: "reminders"
    )
    private var workspaceObservers: [NSObjectProtocol] = []
    private var applicationObserver: NSObjectProtocol?
    private var ticker: Timer?

    init() {
        let savedMinutes = UserDefaults.standard.integer(
            forKey: ReminderSchedule.defaultsKey
        )
        intervalMinutes = ReminderSchedule.clamped(
            savedMinutes == 0 ? ReminderSchedule.defaultMinutes : savedMinutes
        )

        notificationCenter.delegate = notificationPresenter
        observePowerEvents()
        registerLaunchAtLogin()
        startTicker()

        Task { [weak self] in
            await self?.startAwakeSession()
        }
    }

    func updateInterval(to minutes: Int) {
        let newValue = ReminderSchedule.clamped(minutes)
        guard newValue != intervalMinutes else {
            return
        }

        intervalMinutes = newValue
        UserDefaults.standard.set(newValue, forKey: ReminderSchedule.defaultsKey)

        guard !isSleeping else {
            return
        }

        Task { [weak self] in
            await self?.restartReminderSchedule()
        }
    }

    func refreshNotificationPermission() {
        guard !isSleeping else {
            return
        }

        Task { [weak self] in
            guard let self else {
                return
            }

            let currentPermission = await notificationPermission()
            permission = currentPermission

            guard currentPermission == .allowed else {
                cancelPendingNotifications()
                nextReminderDate = nil
                remainingText = "Unavailable"
                return
            }

            if nextReminderDate == nil {
                await scheduleNextNotification()
            }
        }
    }

    func openNotificationSettings() {
        guard let settingsURL = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        ) else {
            return
        }

        NSWorkspace.shared.open(settingsURL)
    }

    private func observePowerEvents() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter

        workspaceObservers.append(
            workspaceCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.stopForSleep()
                }
            }
        )

        workspaceObservers.append(
            workspaceCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    await self?.startAwakeSession()
                }
            }
        )

        applicationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { _ in
            UNUserNotificationCenter.current()
                .removeAllPendingNotificationRequests()
        }
    }

    private func registerLaunchAtLogin() {
        guard SMAppService.mainApp.status == .notRegistered else {
            return
        }

        try? SMAppService.mainApp.register()
    }

    private func startAwakeSession() async {
        isSleeping = false
        startTicker()
        await restartReminderSchedule()
    }

    private func stopForSleep() {
        isSleeping = true
        nextReminderDate = nil
        remainingText = "Paused"
        stopTicker()
        cancelPendingNotifications()
    }

    private func restartReminderSchedule() async {
        cancelPendingNotifications()
        nextReminderDate = nil
        remainingText = "Starting…"
        await scheduleNextNotification()
    }

    private func scheduleNextNotification() async {
        let currentPermission = await notificationPermission()
        permission = currentPermission

        guard currentPermission == .allowed else {
            nextReminderDate = nil
            remainingText = "Unavailable"
            return
        }

        let interval = ReminderSchedule.interval(for: intervalMinutes)
        let scheduledDate = Date().addingTimeInterval(interval)

        let content = UNMutableNotificationContent()
        content.title = "Time to stand up"
        content.body = "Move for a minute, stretch, and reset."
        content.sound = .default
        content.threadIdentifier = "standup.reminders"

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: interval,
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: Self.makeNotificationIdentifier(),
            content: content,
            trigger: trigger
        )

        do {
            try await notificationCenter.add(request)
            nextReminderDate = scheduledDate
            updateRemainingText()
            logger.info(
                "Scheduled reminder for \(scheduledDate, privacy: .public)"
            )
        } catch {
            logger.error(
                "Failed to schedule reminder: \(error.localizedDescription, privacy: .public)"
            )
            permission = .unavailable
            nextReminderDate = nil
            remainingText = "Unavailable"
        }
    }

    private func notificationPermission() async -> NotificationPermission {
        var settings = await notificationCenter.notificationSettings()

        if settings.authorizationStatus == .notDetermined {
            _ = try? await notificationCenter.requestAuthorization(
                options: [.alert, .sound]
            )
            settings = await notificationCenter.notificationSettings()
        }

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            guard settings.alertSetting == .enabled,
                  settings.alertStyle != .none,
                  settings.soundSetting == .enabled
            else {
                return .needsSettings
            }
            return .allowed
        case .notDetermined, .denied:
            return .denied
        @unknown default:
            return .unavailable
        }
    }

    private func cancelPendingNotifications() {
        notificationCenter.removeAllPendingNotificationRequests()
    }

    private static func makeNotificationIdentifier() -> String {
        "\(reminderNotificationIdentifierPrefix).\(UUID().uuidString)"
    }

    private func scheduleFollowingNotification() {
        nextReminderDate = nil
        remainingText = "Starting…"

        Task { [weak self] in
            await self?.scheduleNextNotification()
        }
    }

    private func startTicker() {
        guard ticker == nil else {
            return
        }

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateRemainingText()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func updateRemainingText(now: Date = Date()) {
        guard !isSleeping else {
            remainingText = "Paused"
            return
        }

        guard let nextReminderDate else {
            switch permission {
            case .denied, .needsSettings, .unavailable:
                remainingText = "Unavailable"
            case .checking, .allowed:
                remainingText = "Starting…"
            }
            return
        }

        guard nextReminderDate > now else {
            scheduleFollowingNotification()
            return
        }

        remainingText = ReminderSchedule.remainingText(
            until: nextReminderDate,
            now: now
        )
    }
}
