//
//  MoodWidgetSnapshot.swift
//  moodlog
//

import Foundation

enum MoodWidgetKind {
    static let quickCheckin = "QuickCheckinWidget"
    static let recordSummary = "RecordSummaryWidget"
}

/// 主 App 与小组件共享的最小快照，不包含备注、标签或强度。
struct MoodWidgetSnapshot: Codable, Equatable {
    let totalRecords: Int
    let lastRecordDate: Date?
    let latestMoodType: MoodType?
    let updatedAt: Date

    static let empty = MoodWidgetSnapshot(
        totalRecords: 0,
        lastRecordDate: nil,
        latestMoodType: nil,
        updatedAt: .distantPast
    )
}

enum MoodWidgetSnapshotStore {
    static let appGroupIdentifier = "group.lt.moodlog"
    private static let storageKey = "moodlog.widget.snapshot.v1"

    static func load(
        defaults: UserDefaults? = UserDefaults(suiteName: appGroupIdentifier)
    ) -> MoodWidgetSnapshot? {
        guard let data = defaults?.data(forKey: storageKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try? decoder.decode(MoodWidgetSnapshot.self, from: data)
    }

    @discardableResult
    static func save(
        _ snapshot: MoodWidgetSnapshot,
        defaults: UserDefaults? = UserDefaults(suiteName: appGroupIdentifier)
    ) -> Bool {
        guard let defaults else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        guard let data = try? encoder.encode(snapshot) else { return false }
        defaults.set(data, forKey: storageKey)
        return true
    }
}
