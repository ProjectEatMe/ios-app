import Foundation
import UserNotifications

@MainActor
final class NotificationService: ObservableObject {
    static let shared = NotificationService()

    @Published private(set) var isAuthorized = false

    private let center = UNUserNotificationCenter.current()

    private init() {
        Task { await refreshAuthorizationStatus() }
    }

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            isAuthorized = granted
            return granted
        } catch {
            print("[Notifications] Authorization request failed: \(error)")
            return false
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
    }

    // MARK: - Meal Reminders

    struct MealReminder {
        let identifier: String
        let title: String
        let body: String
        let hour: Int
        let minute: Int
    }

    static let defaultReminders: [MealReminder] = [
        MealReminder(identifier: "reminder.breakfast", title: "Good morning!", body: "Don't forget to log your breakfast.", hour: 8, minute: 30),
        MealReminder(identifier: "reminder.lunch", title: "Lunchtime!", body: "Remember to log what you're eating.", hour: 12, minute: 30),
        MealReminder(identifier: "reminder.dinner", title: "Dinner time!", body: "Log your dinner to stay on track.", hour: 18, minute: 30),
    ]

    static let endOfDayReminder = MealReminder(
        identifier: "reminder.end_of_day",
        title: "How did you eat today?",
        body: "Looks like you haven't logged all your meals. Tap to catch up!",
        hour: 20,
        minute: 30
    )

    func scheduleMealReminders() {
        let allReminders = Self.defaultReminders + [Self.endOfDayReminder]

        for reminder in allReminders {
            var dateComponents = DateComponents()
            dateComponents.hour = reminder.hour
            dateComponents.minute = reminder.minute

            let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)

            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default

            let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)

            center.add(request) { error in
                if let error {
                    print("[Notifications] Failed to schedule \(reminder.identifier): \(error)")
                }
            }
        }
    }

    func cancelAllReminders() {
        let ids = (Self.defaultReminders + [Self.endOfDayReminder]).map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: - Reminder Preferences

    private static let remindersEnabledKey = "notificationService.remindersEnabled"

    var remindersEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.remindersEnabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.remindersEnabledKey)
            if newValue {
                scheduleMealReminders()
            } else {
                cancelAllReminders()
            }
            objectWillChange.send()
        }
    }

    func setupRemindersIfAuthorized() async {
        await refreshAuthorizationStatus()
        if isAuthorized && remindersEnabled {
            scheduleMealReminders()
        }
    }
}
