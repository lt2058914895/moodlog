//
//  ConsultationReportService.swift
//  moodlog
//
//  Builds a privacy-preserving consultation preparation report on device.
//

import CoreData
import Foundation

enum ConsultationReportRange: String, CaseIterable, Identifiable {
    case fourWeeks
    case twelveWeeks
    case twentySixWeeks
    case fiftyTwoWeeks
    case custom

    var id: String { rawValue }

    var weeks: Int? {
        switch self {
        case .fourWeeks: return 4
        case .twelveWeeks: return 12
        case .twentySixWeeks: return 26
        case .fiftyTwoWeeks: return 52
        case .custom: return nil
        }
    }

    var displayName: String {
        switch self {
        case .fourWeeks: return L.localized("report.range_4_weeks")
        case .twelveWeeks: return L.localized("report.range_12_weeks")
        case .twentySixWeeks: return L.localized("report.range_26_weeks")
        case .fiftyTwoWeeks: return L.localized("report.range_52_weeks")
        case .custom: return L.localized("report.range_custom")
        }
    }

    func dateRange(customStart: Date, customEnd: Date) -> (start: Date, end: Date) {
        if let weeks {
            let end = Date().endOfDay
            let start = Calendar.current.date(
                byAdding: .day,
                value: -(weeks * 7 - 1),
                to: Date().startOfDay
            ) ?? Date().startOfDay
            return (start, end)
        }

        let calendar = Calendar.current
        let normalizedStart = calendar.startOfDay(for: min(customStart, customEnd))
        let normalizedEnd = calendar.startOfDay(for: max(customStart, customEnd))
        let exclusiveEnd = calendar.date(byAdding: .day, value: 1, to: normalizedEnd) ?? customEnd
        return (normalizedStart, exclusiveEnd)
    }
}

struct ConsultationReportSnapshot {
    let startDate: Date
    let endDate: Date
    let totalRecords: Int
    let activeDays: Int
    let periodDays: Int
    let averageIntensity: Double
    let moods: [MoodDistributionStat]
    let tags: [ConsultationReportTagStat]
    let weekdays: [ConsultationReportPeriodStat]
    let timeOfDays: [ConsultationReportPeriodStat]
    let patterns: [String]
    let questions: [String]
    let recordsWithNotes: [ConsultationReportRecord]

    var meetsMinimumSample: Bool {
        totalRecords >= 12 && activeDays >= 5
    }

    var dominantMood: MoodType? {
        moods.first?.mood
    }

    var isMoodSpread: Bool {
        let second = moods.dropFirst().first?.percentage
        return !MoodDistributionRule.isClearlyDominant(
            topPercentage: moods.first?.percentage ?? 0,
            secondPercentage: second
        )
    }

    var dominantDescription: String {
        guard let first = moods.first else {
            return L.localized("report.no_data")
        }
        if isMoodSpread, moods.count >= 2 {
            return String(
                format: L.localized("report.mood_spread"),
                moods[0].mood.displayName,
                moods[1].mood.displayName
            )
        }
        return String(format: L.localized("report.mood_dominant"), first.mood.displayName)
    }
}

struct ConsultationReportTagStat: Identifiable {
    let name: String
    let count: Int
    let averageIntensity: Double
    let dominantMood: MoodType

    var id: String { name }
    var displayName: String { MoodDataManager.displayName(forTagName: name) }
}

struct ConsultationReportPeriodStat: Identifiable {
    let name: String
    let count: Int
    let averageIntensity: Double

    var id: String { name }
}

struct ConsultationReportRecord: Identifiable {
    let id: UUID
    let date: Date
    let mood: MoodType
    let intensity: Int
    let tags: [String]
    let note: String
}

final class ConsultationReportService {
    private let dataManager: MoodDataManager

    init(dataManager: MoodDataManager = .shared) {
        self.dataManager = dataManager
    }

    func makeReport(startDate: Date, endDate: Date) -> ConsultationReportSnapshot {
        let records = dataManager.fetchRecords(from: startDate, to: endDate)
        let distribution = dataManager.fetchMoodDistributionDetails(from: startDate, to: endDate)
        let rankedMoods = MoodDistributionRanker.rank(distribution)

        let calendar = Calendar.current
        let uniqueDays = Set(records.compactMap { $0.createdAt?.startOfDay })
        let totalRecords = records.count
        let totalIntensity = records.reduce(0) { $0 + Double($1.intensity) }
        let averageIntensity = totalRecords > 0 ? totalIntensity / Double(totalRecords) : 0

        var mutableTagStats: [String: (count: Int, intensity: Int, moods: [MoodType: Int])] = [:]
        var weekdayAggregates: [Int: (count: Int, intensity: Int)] = [:]
        var timeAggregates: [Int: (count: Int, intensity: Int)] = [:]

        for record in records {
            guard let createdAt = record.createdAt else { continue }
            let mood = MoodType.from(rawValue: record.moodType)
            let intensity = Int(record.intensity)

            let weekday = calendar.component(.weekday, from: createdAt)
            var weekdayAggregate = weekdayAggregates[weekday] ?? (0, 0)
            weekdayAggregate.count += 1
            weekdayAggregate.intensity += intensity
            weekdayAggregates[weekday] = weekdayAggregate

            let timeBucket = Self.timeBucket(for: calendar.component(.hour, from: createdAt))
            var timeAggregate = timeAggregates[timeBucket] ?? (0, 0)
            timeAggregate.count += 1
            timeAggregate.intensity += intensity
            timeAggregates[timeBucket] = timeAggregate

            for tagName in MoodDataManager.tagNamesFromRecord(record) {
                var tagAggregate = mutableTagStats[tagName] ?? (0, 0, [:])
                tagAggregate.count += 1
                tagAggregate.intensity += intensity
                tagAggregate.moods[mood, default: 0] += 1
                mutableTagStats[tagName] = tagAggregate
            }
        }

        let tags = mutableTagStats.map { name, aggregate in
            let dominantMood = aggregate.moods.max { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return MoodType.allCases.firstIndex(of: lhs.key)! >
                    MoodType.allCases.firstIndex(of: rhs.key)!
            }?.key ?? .neutral
            return ConsultationReportTagStat(
                name: name,
                count: aggregate.count,
                averageIntensity: Double(aggregate.intensity) / Double(max(aggregate.count, 1)),
                dominantMood: dominantMood
            )
        }
        .sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.name < $1.name
        }

        let weekdayNames = Self.localizedWeekdayNames()
        let weekdays = weekdayAggregates.map { weekday, aggregate in
            ConsultationReportPeriodStat(
                name: weekdayNames[weekday - 1],
                count: aggregate.count,
                averageIntensity: Double(aggregate.intensity) / Double(max(aggregate.count, 1))
            )
        }
        .sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.averageIntensity > $1.averageIntensity
        }

        let timeOrder = [0: 0, 1: 1, 2: 2, 3: 3]
        let timeOfDays = timeAggregates.map { bucket, aggregate in
            ConsultationReportPeriodStat(
                name: Self.localizedTimeBucket(bucket),
                count: aggregate.count,
                averageIntensity: Double(aggregate.intensity) / Double(max(aggregate.count, 1))
            )
        }
        .sorted {
            let leftOrder = timeOrder[Self.timeBucketOrderIndex($0.name)] ?? 99
            let rightOrder = timeOrder[Self.timeBucketOrderIndex($1.name)] ?? 99
            return leftOrder < rightOrder
        }

        let recordsWithNotes = records
            .filter { !($0.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
            .map { record in
                ConsultationReportRecord(
                    id: record.id ?? UUID(),
                    date: record.createdAt ?? Date(),
                    mood: MoodType.from(rawValue: record.moodType),
                    intensity: Int(record.intensity),
                    tags: MoodDataManager.tagNamesFromRecord(record)
                        .map { MoodDataManager.displayName(forTagName: $0) },
                    note: record.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                )
            }

        let periodDays = max(
            calendar.dateComponents(
                [.day],
                from: startDate.startOfDay,
                to: endDate.startOfDay
            ).day ?? 0,
            1
        )
        let patterns = Self.makePatterns(
            moods: rankedMoods,
            tags: tags,
            weekdays: weekdays,
            timeOfDays: timeOfDays,
            totalRecords: totalRecords,
            activeDays: uniqueDays.count,
            periodDays: periodDays,
            averageIntensity: averageIntensity
        )
        let questions = Self.makeQuestions(moods: rankedMoods, tags: tags)

        return ConsultationReportSnapshot(
            startDate: startDate,
            endDate: endDate,
            totalRecords: totalRecords,
            activeDays: uniqueDays.count,
            periodDays: periodDays,
            averageIntensity: averageIntensity,
            moods: rankedMoods,
            tags: tags,
            weekdays: weekdays,
            timeOfDays: timeOfDays,
            patterns: patterns,
            questions: questions,
            recordsWithNotes: recordsWithNotes
        )
    }

    private static func makePatterns(
        moods: [MoodDistributionStat],
        tags: [ConsultationReportTagStat],
        weekdays: [ConsultationReportPeriodStat],
        timeOfDays: [ConsultationReportPeriodStat],
        totalRecords: Int,
        activeDays: Int,
        periodDays: Int,
        averageIntensity: Double
    ) -> [String] {
        guard totalRecords > 0 else {
            return [L.localized("report.pattern_no_data")]
        }

        var result: [String] = []
        if let topMood = moods.first {
            result.append(String(
                format: L.localized("report.pattern_top_mood"),
                topMood.mood.displayName,
                topMood.count,
                topMood.percentage
            ))
        }

        if let topTag = tags.first(where: { $0.count >= 5 }) {
            let difference = topTag.averageIntensity - averageIntensity
            if difference >= 0.5 {
                result.append(String(
                    format: L.localized("report.pattern_tag_higher"),
                    topTag.displayName,
                    topTag.dominantMood.displayName,
                    difference
                ))
            } else {
                result.append(String(
                    format: L.localized("report.pattern_tag"),
                    topTag.displayName,
                    topTag.count,
                    topTag.dominantMood.displayName
                ))
            }
        }

        if let topWeekday = weekdays.first(where: { $0.count >= 3 }) {
            result.append(String(
                format: L.localized("report.pattern_weekday"),
                topWeekday.name,
                topWeekday.count
            ))
        }

        if let topTime = timeOfDays.max(by: { $0.count < $1.count }),
           topTime.count >= 3 {
            result.append(String(
                format: L.localized("report.pattern_time"),
                topTime.name,
                topTime.count
            ))
        }

        let recordRate = Double(activeDays) / Double(max(periodDays, 1)) * 100
        result.append(String(
            format: L.localized("report.pattern_active_days"),
            activeDays,
            periodDays,
            recordRate
        ))

        return Array(result.prefix(4))
    }

    private static func makeQuestions(
        moods: [MoodDistributionStat],
        tags: [ConsultationReportTagStat]
    ) -> [String] {
        var result: [String] = []
        if let mood = moods.first?.mood {
            result.append(String(format: L.localized("report.question_mood"), mood.displayName))
        }
        if let tag = tags.first {
            result.append(String(format: L.localized("report.question_tag"), tag.displayName))
        }
        result.append(L.localized("report.question_change"))
        result.append(L.localized("report.question_priority"))
        return result
    }

    private static func timeBucket(for hour: Int) -> Int {
        switch hour {
        case 5..<12: return 0
        case 12..<18: return 1
        case 18..<23: return 2
        default: return 3
        }
    }

    private static func localizedWeekdayNames() -> [String] {
        let symbols = Calendar.current.shortWeekdaySymbols
        guard symbols.count == 7 else {
            return (1...7).map(String.init)
        }
        return (2...7).map { symbols[$0 - 1] } + [symbols[0]]
    }

    private static func localizedTimeBucket(_ bucket: Int) -> String {
        switch bucket {
        case 0: return L.localized("report.time_morning")
        case 1: return L.localized("report.time_afternoon")
        case 2: return L.localized("report.time_evening")
        default: return L.localized("report.time_night")
        }
    }

    private static func timeBucketOrderIndex(_ name: String) -> Int {
        if name == L.localized("report.time_morning") { return 0 }
        if name == L.localized("report.time_afternoon") { return 1 }
        if name == L.localized("report.time_evening") { return 2 }
        return 3
    }
}
