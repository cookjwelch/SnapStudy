import Foundation
import UserNotifications

/// The only place in the app that talks to iOS notifications.
enum ReminderService {

    /// Shows the system "Allow Notifications?" prompt the first time.
    /// Returns true if the user allowed notifications.
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        } catch {
            print("😡 ERROR: \(error.localizedDescription) requesting notification permission")
            return false
        }
    }

    /// True if the user has allowed notifications for SnapStudy.
    static func isAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    /// Replaces all pending reminders with the planned ones.
    static func schedule(_ reminders: [PlannedReminder], calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = "Time to study"
            content.body = reminder.dueCount == 1
                ? "1 card is due. A quick review keeps it fresh."
                : "\(reminder.dueCount) cards are due. A quick review keeps them fresh."
            content.sound = .default

            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            let request = UNNotificationRequest(
                identifier: "due-reminder-\(reminder.date.timeIntervalSince1970)",
                content: content,
                trigger: trigger
            )
            do {
                try await center.add(request)
            } catch {
                print("😡 ERROR: \(error.localizedDescription) scheduling reminder for \(reminder.date)")
            }
        }
    }

    /// Removes every pending reminder, for example after sign-out.
    static func clearAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
