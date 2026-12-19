//
//  AppRouter.swift
//  moodlog
//

import Combine
import Foundation

struct QuickCheckinRequest: Equatable {
    let id: UUID
    let mood: MoodType?

    init(mood: MoodType?) {
        self.id = UUID()
        self.mood = mood
    }
}

/// 处理来自小组件等系统入口的 App 内导航。
final class AppRouter: ObservableObject {
    @Published var selectedTab: MainTabView.Tab = .checkin
    @Published private(set) var quickCheckinRequest: QuickCheckinRequest?

    func handle(_ url: URL) {
        guard MoodDeepLink.isCheckin(url) else { return }
        selectedTab = .checkin
        quickCheckinRequest = QuickCheckinRequest(mood: MoodDeepLink.mood(from: url))
    }

    func consume(_ request: QuickCheckinRequest) {
        guard quickCheckinRequest?.id == request.id else { return }
        quickCheckinRequest = nil
    }
}
