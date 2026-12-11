//
//  Persistence.swift
//  moodlog
//
//  Created by deppon on 2026/6/25.
//

import CoreData
import os.log

private final class PersistenceLoadState: @unchecked Sendable {
    var error: Error?
}

struct PersistenceController {
    static let shared = PersistenceController()

    static var preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext

        // 创建示例情绪记录
        let moodTypes: [(type: String, intensity: Int16)] = [
            ("happy", 8),
            ("sad", 4),
            ("anxious", 6),
            ("happy", 9),
            ("neutral", 3),
            ("happy", 7),
            ("angry", 5),
            ("happy", 6),
            ("anxious", 7),
            ("relaxed", 4),
        ]

        for (index, mood) in moodTypes.enumerated() {
            let record = MoodRecord(context: viewContext)
            record.id = UUID()
            record.moodType = mood.type
            record.intensity = mood.intensity
            record.createdAt = Calendar.current.date(byAdding: .hour, value: -index * 3, to: Date())
            record.updatedAt = record.createdAt
        }

        do {
            try viewContext.save()
        } catch {
            Logger(subsystem: "com.moodlog.app", category: "Persistence")
                .error("Failed to save preview data: \(error.localizedDescription)")
        }
        return result
    }()

    let container: NSPersistentContainer
    let storeLoadError: Error?

    /// 后台上下文，用于耗时的查询操作
    private(set) var backgroundContext: NSManagedObjectContext

    init(inMemory: Bool = false) {
        let container = NSPersistentContainer(name: "moodlog")
        var configurationError: Error?

        if inMemory {
            if let description = container.persistentStoreDescriptions.first {
                description.url = URL(fileURLWithPath: "/dev/null")
            } else {
                configurationError = PersistenceError.missingStoreDescription
            }
        }

        // 启用自动轻量迁移
        for description in container.persistentStoreDescriptions {
            description.setOption(true as NSObject, forKey: NSMigratePersistentStoresAutomaticallyOption)
            description.setOption(true as NSObject, forKey: NSInferMappingModelAutomaticallyOption)
        }

        var loadError = configurationError
        if configurationError == nil {
            let semaphore = DispatchSemaphore(value: 0)
            let loadState = PersistenceLoadState()
            container.loadPersistentStores { _, error in
                loadState.error = error
                semaphore.signal()
            }
            semaphore.wait()
            loadError = loadState.error
        }

        self.container = container
        self.storeLoadError = loadError

        // 配置主上下文
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy

        // 配置后台上下文
        backgroundContext = container.newBackgroundContext()
        backgroundContext.automaticallyMergesChangesFromParent = true
        backgroundContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    /// 在后台上下文中执行操作
    func performBackgroundTask(_ block: @escaping (NSManagedObjectContext) -> Void) {
        container.performBackgroundTask(block)
    }
}

private enum PersistenceError: LocalizedError {
    case missingStoreDescription

    var errorDescription: String? {
        "The persistent store description is unavailable."
    }
}
