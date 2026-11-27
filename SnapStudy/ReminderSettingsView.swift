import SwiftUI

/// Keys for the reminder settings saved on the phone with @AppStorage.
enum ReminderSettings {
    static let enabledKey = "reminderEnabled"
    static let minutesKey = "reminderMinutesAfterMidnight"
    static let defaultMinutes = 9 * 60   // 9:00 AM
}

/// Turn the daily study reminder on or off and choose its time.
struct ReminderSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ReminderSettings.enabledKey) private var isEnabled = false
    @AppStorage(ReminderSettings.minutesKey) private var minutes = ReminderSettings.defaultMinutes
    @State private var permissionDenied = false
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Daily reminder", isOn: $isEnabled)
                    if isEnabled {
                        DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text("You'll get a reminder only on days when cards are due.")
                }
                .themedRow(.plain)

                if permissionDenied {
                    Section {
                        Text("Notifications are off for SnapStudy. Turn them on in Settings.")
                            .foregroundStyle(theme.error)
                    }
                    .themedRow(.plain)
                }
            }
            .themedListBackground()
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: isEnabled) { _, enabled in
                guard enabled else { return }
                Task { await askPermission() }
            }
        }
    }

    /// The DatePicker works with a Date, but we save minutes after midnight,
    /// so this binding converts between the two.
    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(byAdding: .minute, value: minutes, to: Calendar.current.startOfDay(for: .now)) ?? .now
        } set: { newTime in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: newTime)
            minutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
        }
    }

    private func askPermission() async {
        let allowed = await ReminderService.requestPermission()
        permissionDenied = !allowed
        if !allowed {
            print("😡 ERROR: Notification permission denied, turning the reminder off")
            isEnabled = false
        }
    }
}
