//
//  MoodWidgetRefreshService.swift
//  moodlog
//

import Foundation
import WidgetKit

@MainActor
private final class WidgetReloadDebouncer {
    static let shared = WidgetReloadDebouncer()

    private var pendingTask: Task<Void, Never>?

    func scheduleReload(for kind: String, delayNanoseconds: UInt64 = 350_000_000) {
        pendingTask?.cancel()
        pendingTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
            self?.pendingTask = nil
        }
    }
}

enum MoodWidgetRefreshService {
    static func refresh(using dataManager: any MoodDataManaging = MoodDataManager.shared) {
        let latestRecord = dataManager.fetchLatestRecordInfo()
        update(
            totalRecords: dataManager.fetchRecordCount(),
            lastRecordDate: latestRecord?.date,
            latestMoodType: latestRecord?.moodType
        )
    }

    static func update(
        totalRecords: Int,
        lastRecordDate: Date?,
        latestMoodType: MoodType?
    ) {
        let snapshot = MoodWidgetSnapshot(
            totalRecords: max(totalRecords, 0),
            lastRecordDate: lastRecordDate,
            latestMoodType: latestMoodType,
            updatedAt: Date()
        )
        guard MoodWidgetSnapshotStore.save(snapshot) else { return }
        Task { @MainActor in
            WidgetReloadDebouncer.shared.scheduleReload(for: MoodWidgetKind.recordSummary)
        }
    }
}
