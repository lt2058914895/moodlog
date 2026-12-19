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
    @StateObject private var appRouter = AppRouter()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        Self.removeLegacyDailyReminder()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let storeLoadError = persistenceController.storeLoadError {
                    PersistenceErrorView(error: storeLoadError)
                } else if hasCompletedOnboarding {
                    MainTabView(router: appRouter)
                        .environment(\.managedObjectContext, persistenceController.container.viewContext)
                } else {
                    OnboardingView()
                        .environment(\.managedObjectContext, persistenceController.container.viewContext)
                }
            }
            .onOpenURL { url in
                appRouter.handle(url)
            }
            .onAppear {
                MoodWidgetRefreshService.refresh()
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

private struct PersistenceErrorView: View {
    let error: Error

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 42, weight: .medium))
                .foregroundColor(Color("WarningColor"))

            Text(L.localized("persistence.error_title"))
                .font(.title3.bold())
                .multilineTextAlignment(.center)

            Text(L.localized("persistence.error_message"))
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(error.localizedDescription)
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
        }
        .padding(28)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(UIColor.systemGroupedBackground))
    }
}
