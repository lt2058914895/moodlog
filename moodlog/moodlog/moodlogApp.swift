//
//  moodlogApp.swift
//  moodlog
//
//  Created by deppon on 2026/6/25.
//

import SwiftUI
import UserNotifications

@main
struct moodlogApp: App {
    let persistenceController = PersistenceController.shared
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        Self.removeLegacyDailyReminder()
    }

    var body: some Scene {
        WindowGroup {
            if hasCompletedOnboarding {
                MainTabView()
                    .environment(\.managedObjectContext, persistenceController.container.viewContext)
            } else {
                OnboardingView()
                    .environment(\.managedObjectContext, persistenceController.container.viewContext)
            }
        }
    }

    /// v1.6 移除了每日提醒；清理旧版本可能仍保留的本地通知和设置。
    private static func removeLegacyDailyReminder() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["moodlog.daily.reminder"])
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: ["moodlog.daily.reminder"])

        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "hasOfferedDailyReminder")
        defaults.removeObject(forKey: "dailyReminderEnabled")
        defaults.removeObject(forKey: "dailyReminderHour")
        defaults.removeObject(forKey: "dailyReminderMinute")
    }
}
