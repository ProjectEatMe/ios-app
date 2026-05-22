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
        let calendar = Calendar.current

        // Build dynamic reminders from stored times
        let breakfastComponents = calendar.dateComponents([.hour, .minute], from: breakfastTime)
        let lunchComponents = calendar.dateComponents([.hour, .minute], from: lunchTime)
        let dinnerComponents = calendar.dateComponents([.hour, .minute], from: dinnerTime)

        let dynamicReminders: [MealReminder] = [
            MealReminder(
                identifier: "reminder.breakfast",
                title: "Good morning!",
                body: "Don't forget to log your breakfast.",
                hour: breakfastComponents.hour ?? 8,
                minute: breakfastComponents.minute ?? 30
            ),
            MealReminder(
                identifier: "reminder.lunch",
                title: "Lunchtime!",
                body: "Remember to log what you're eating.",
                hour: lunchComponents.hour ?? 12,
                minute: lunchComponents.minute ?? 30
            ),
            MealReminder(
                identifier: "reminder.dinner",
                title: "Dinner time!",
                body: "Log your dinner to stay on track.",
                hour: dinnerComponents.hour ?? 18,
                minute: dinnerComponents.minute ?? 30
            ),
        ]

        let allReminders = dynamicReminders + [Self.endOfDayReminder]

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
    private static let breakfastTimeKey = "notificationService.breakfastTime"
    private static let lunchTimeKey = "notificationService.lunchTime"
    private static let dinnerTimeKey = "notificationService.dinnerTime"

    // Default times: 8:30 AM, 12:30 PM, 6:30 PM
    private static let defaultBreakfastTime: Date = {
        Calendar.current.date(from: DateComponents(hour: 8, minute: 30)) ?? Date()
    }()
    private static let defaultLunchTime: Date = {
        Calendar.current.date(from: DateComponents(hour: 12, minute: 30)) ?? Date()
    }()
    private static let defaultDinnerTime: Date = {
        Calendar.current.date(from: DateComponents(hour: 18, minute: 30)) ?? Date()
    }()

    var breakfastTime: Date {
        get { loadTime(forKey: Self.breakfastTimeKey) ?? Self.defaultBreakfastTime }
        set {
            saveTime(newValue, forKey: Self.breakfastTimeKey)
            rescheduleIfEnabled()
        }
    }

    var lunchTime: Date {
        get { loadTime(forKey: Self.lunchTimeKey) ?? Self.defaultLunchTime }
        set {
            saveTime(newValue, forKey: Self.lunchTimeKey)
            rescheduleIfEnabled()
        }
    }

    var dinnerTime: Date {
        get { loadTime(forKey: Self.dinnerTimeKey) ?? Self.defaultDinnerTime }
        set {
            saveTime(newValue, forKey: Self.dinnerTimeKey)
            rescheduleIfEnabled()
        }
    }

    private func loadTime(forKey key: String) -> Date? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Date.self, from: data)
    }

    private func saveTime(_ date: Date, forKey key: String) {
        if let data = try? JSONEncoder().encode(date) {
            UserDefaults.standard.set(data, forKey: key)
        }
        objectWillChange.send()
    }

    private func rescheduleIfEnabled() {
        if remindersEnabled {
            cancelAllReminders()
            scheduleMealReminders()
        }
    }

    func formattedTime(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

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
