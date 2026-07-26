import AppKit
import Combine
import ServiceManagement
import UserNotifications

private let reminderNotificationIdentifier = "standup.reminder"

enum NotificationPermission: Equatable {
    case checking
    case allowed
    case denied

    var label: String {
        switch self {
        case .checking:
            return "Checking notifications"
        case .allowed:
            return "Reminder active"
        case .denied:
            return "Notifications disabled"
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
        completionHandler([.banner, .sound])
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

        resetCountdown()
        Task { [weak self] in
            await self?.scheduleNotificationIfAllowed()
        }
    }

    func refreshNotificationPermission() {
        guard permission == .denied, !isSleeping else {
            return
        }

        Task { [weak self] in
            guard let self else {
                return
            }

            let settings = await notificationCenter.notificationSettings()
            guard Self.isAuthorized(settings.authorizationStatus) else {
                return
            }

            await startAwakeSession()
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
            UNUserNotificationCenter.current().removePendingNotificationRequests(
                withIdentifiers: [reminderNotificationIdentifier]
            )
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
        await scheduleNotificationIfAllowed()
    }

    private func stopForSleep() {
        isSleeping = true
        nextReminderDate = nil
        remainingText = "Paused"
        stopTicker()
        notificationCenter.removePendingNotificationRequests(
            withIdentifiers: [reminderNotificationIdentifier]
        )
    }

    private func scheduleNotificationIfAllowed() async {
        notificationCenter.removePendingNotificationRequests(
            withIdentifiers: [reminderNotificationIdentifier]
        )

        let settings = await notificationCenter.notificationSettings()
        var isAuthorized = Self.isAuthorized(settings.authorizationStatus)

        if settings.authorizationStatus == .notDetermined {
            isAuthorized = (try? await notificationCenter.requestAuthorization(
                options: [.alert, .sound]
            )) ?? false
        }

        guard isAuthorized else {
            permission = .denied
            nextReminderDate = nil
            remainingText = "Unavailable"
            return
        }

        permission = .allowed
        resetCountdown()

        let content = UNMutableNotificationContent()
        content.title = "Time to stand up"
        content.body = "Move for a minute, stretch, and reset."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: ReminderSchedule.interval(for: intervalMinutes),
            repeats: true
        )
        let request = UNNotificationRequest(
            identifier: reminderNotificationIdentifier,
            content: content,
            trigger: trigger
        )

        do {
            try await notificationCenter.add(request)
        } catch {
            permission = .denied
            nextReminderDate = nil
            remainingText = "Unavailable"
        }
    }

    private static func isAuthorized(
        _ status: UNAuthorizationStatus
    ) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined, .denied:
            return false
        @unknown default:
            return false
        }
    }

    private func resetCountdown() {
        nextReminderDate = Date().addingTimeInterval(
            ReminderSchedule.interval(for: intervalMinutes)
        )
        updateRemainingText()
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

        guard var nextReminderDate else {
            remainingText = permission == .denied ? "Unavailable" : "Starting…"
            return
        }

        let interval = ReminderSchedule.interval(for: intervalMinutes)
        while nextReminderDate <= now {
            nextReminderDate = nextReminderDate.addingTimeInterval(interval)
        }

        self.nextReminderDate = nextReminderDate
        remainingText = ReminderSchedule.remainingText(
            until: nextReminderDate,
            now: now
        )
    }
}
