//
//  ConsultationReportService.swift
//  moodlog
//
//  Builds a privacy-preserving emotion report on device.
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
            let calendar = Calendar.current
            let todayStart = calendar.startOfDay(for: Date())
            let start = Calendar.current.date(
                byAdding: .day,
                value: -(weeks * 7 - 1),
                to: todayStart
            ) ?? todayStart
            let end = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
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
    let trend: ConsultationReportTrend
    let domains: [ConsultationReportDomainStat]
    let weekdays: [ConsultationReportPeriodStat]
    let timeOfDays: [ConsultationReportPeriodStat]
    let dateHighlights: [ConsultationReportDateHighlight]
    let patterns: [String]
    let questions: [String]
    let recordsWithNotes: [ConsultationReportRecord]

    var meetsMinimumSample: Bool {
        ConsultationReportSample(
            totalRecords: totalRecords,
            activeDays: activeDays
        ).meetsMinimumSample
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

struct ConsultationReportSample {
    static let minimumRecords = 12
    static let minimumActiveDays = 5

    let totalRecords: Int
    let activeDays: Int

    var meetsMinimumSample: Bool {
        totalRecords >= Self.minimumRecords && activeDays >= Self.minimumActiveDays
    }
}

enum ConsultationReportResult {
    case ready(ConsultationReportSnapshot)
    case insufficient(ConsultationReportSample)
}

struct ConsultationReportTagStat: Identifiable {
    let name: String
    let count: Int
    let averageIntensity: Double
    let dominantMood: MoodType

    var id: String { name }
    var displayName: String { MoodDataManager.displayName(forTagName: name) }
}

struct ConsultationReportTrendSegment {
    let startDate: Date
    let endDate: Date
    let recordCount: Int
    let activeDays: Int
    let averageIntensity: Double
    let dominantMood: MoodType?

    var meetsMinimumSample: Bool {
        recordCount >= ConsultationReportTrend.minimumSegmentRecords
            && activeDays >= ConsultationReportTrend.minimumSegmentActiveDays
    }
}

struct ConsultationReportTrend {
    static let minimumSegmentRecords = 6
    static let minimumSegmentActiveDays = 3

    let firstHalf: ConsultationReportTrendSegment
    let secondHalf: ConsultationReportTrendSegment

    var isAvailable: Bool {
        firstHalf.meetsMinimumSample && secondHalf.meetsMinimumSample
    }
}

struct ConsultationReportDomainStat: Identifiable {
    let category: TagCategory
    let count: Int
    let averageIntensity: Double
    let dominantMood: MoodType

    var id: TagCategory { category }
    var displayName: String { category.displayName }
}

enum ConsultationReportDateHighlightReason {
    case mostRecords
    case highestIntensity
    case mostRecent
    case mixedMoods

    var displayName: String {
        switch self {
        case .mostRecords:
            return L.localized("report.pdf_date_reason_most_records")
        case .highestIntensity:
            return L.localized("report.pdf_date_reason_highest_intensity")
        case .mostRecent:
            return L.localized("report.pdf_date_reason_most_recent")
        case .mixedMoods:
            return L.localized("report.pdf_date_reason_mixed_moods")
        }
    }
}

struct ConsultationReportDateHighlight: Identifiable {
    let date: Date
    let recordCount: Int
    let averageIntensity: Double
    let peakIntensity: Int
    let dominantMood: MoodType
    let reasons: [ConsultationReportDateHighlightReason]
    let tagNames: [String]

    var id: Date { date }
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

private struct ConsultationReportDayAggregate {
    let date: Date
    let recordCount: Int
    let averageIntensity: Double
    let peakIntensity: Int
    let moodCounts: [MoodType: Int]
    let tagCounts: [String: Int]

    var distinctMoodCount: Int {
        moodCounts.values.filter { $0 > 0 }.count
    }
}

final class ConsultationReportService {
    private let dataManager: MoodDataManager

    init(dataManager: MoodDataManager = .shared) {
        self.dataManager = dataManager
    }

    func makeReport(startDate: Date, endDate: Date) -> ConsultationReportResult {
        let records = dataManager.fetchRecords(from: startDate, to: endDate)
        let calendar = Calendar.current
        let uniqueDays = Set(records.compactMap { $0.createdAt?.startOfDay })
        let sample = ConsultationReportSample(
            totalRecords: records.count,
            activeDays: uniqueDays.count
        )
        guard sample.meetsMinimumSample else {
            return .insufficient(sample)
        }

        let distribution = dataManager.fetchMoodDistributionDetails(from: startDate, to: endDate)
        let rankedMoods = MoodDistributionRanker.rank(distribution)
        let totalRecords = sample.totalRecords
        let totalIntensity = records.reduce(0) { $0 + Double($1.intensity) }
        let averageIntensity = totalRecords > 0 ? totalIntensity / Double(totalRecords) : 0

        var mutableTagStats: [String: (count: Int, intensity: Int, moods: [MoodType: Int])] = [:]
        var domainAggregates: [TagCategory: (count: Int, intensity: Int, moods: [MoodType: Int])] = [:]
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

            let recordCategories = Set(
                (record.tags as? Set<ActivityTag> ?? [])
                    .compactMap(Self.tagCategory(for:))
            )
            for category in recordCategories {
                var domainAggregate = domainAggregates[category] ?? (0, 0, [:])
                domainAggregate.count += 1
                domainAggregate.intensity += intensity
                domainAggregate.moods[mood, default: 0] += 1
                domainAggregates[category] = domainAggregate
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

        let domains = domainAggregates.compactMap { category, aggregate -> ConsultationReportDomainStat? in
            guard let dominantMood = Self.mostFrequentMood(in: aggregate.moods) else {
                return nil
            }
            return ConsultationReportDomainStat(
                category: category,
                count: aggregate.count,
                averageIntensity: Double(aggregate.intensity) / Double(max(aggregate.count, 1)),
                dominantMood: dominantMood
            )
        }
        .sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            if $0.averageIntensity != $1.averageIntensity {
                return $0.averageIntensity > $1.averageIntensity
            }
            let leftOrder = TagCategory.allCases.firstIndex(of: $0.category) ?? 99
            let rightOrder = TagCategory.allCases.firstIndex(of: $1.category) ?? 99
            return leftOrder < rightOrder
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
        let trend = Self.makeTrend(
            records: records,
            startDate: startDate,
            endDate: endDate
        )
        let dateHighlights = Self.makeDateHighlights(records: records)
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

        return .ready(
            ConsultationReportSnapshot(
                startDate: startDate,
                endDate: endDate,
                totalRecords: totalRecords,
                activeDays: sample.activeDays,
                periodDays: periodDays,
                averageIntensity: averageIntensity,
                moods: rankedMoods,
                tags: tags,
                trend: trend,
                domains: domains,
                weekdays: weekdays,
                timeOfDays: timeOfDays,
                dateHighlights: dateHighlights,
                patterns: patterns,
                questions: questions,
                recordsWithNotes: recordsWithNotes
            )
        )
    }

    private static func makeTrend(
        records: [MoodRecord],
        startDate: Date,
        endDate: Date
    ) -> ConsultationReportTrend {
        let calendar = Calendar.current
        let start = startDate.startOfDay
        let end = endDate.startOfDay
        let periodDays = max(
            calendar.dateComponents([.day], from: start, to: end).day ?? 1,
            1
        )
        let firstHalfDays = (periodDays + 1) / 2
        let splitDate = min(
            calendar.date(byAdding: .day, value: firstHalfDays, to: start) ?? end,
            end
        )

        func makeSegment(from segmentStart: Date, to segmentEnd: Date) -> ConsultationReportTrendSegment {
            let segmentRecords = records.filter { record in
                guard let date = record.createdAt else { return false }
                return date >= segmentStart && date < segmentEnd
            }
            let activeDays = Set(segmentRecords.compactMap { $0.createdAt?.startOfDay }).count
            let totalIntensity = segmentRecords.reduce(0) {
                $0 + Double($1.intensity)
            }
            var moodCounts: [MoodType: Int] = [:]
            for record in segmentRecords {
                moodCounts[MoodType.from(rawValue: record.moodType), default: 0] += 1
            }
            return ConsultationReportTrendSegment(
                startDate: segmentStart,
                endDate: segmentEnd,
                recordCount: segmentRecords.count,
                activeDays: activeDays,
                averageIntensity: segmentRecords.isEmpty
                    ? 0
                    : totalIntensity / Double(segmentRecords.count),
                dominantMood: mostFrequentMood(in: moodCounts)
            )
        }

        return ConsultationReportTrend(
            firstHalf: makeSegment(from: start, to: splitDate),
            secondHalf: makeSegment(from: splitDate, to: end)
        )
    }

    private static func makeDateHighlights(records: [MoodRecord]) -> [ConsultationReportDateHighlight] {
        var recordsByDay: [Date: [MoodRecord]] = [:]
        for record in records {
            guard let date = record.createdAt?.startOfDay else { continue }
            recordsByDay[date, default: []].append(record)
        }

        let days = recordsByDay.map { date, dayRecords -> ConsultationReportDayAggregate in
            var moodCounts: [MoodType: Int] = [:]
            var tagCounts: [String: Int] = [:]
            var totalIntensity = 0
            var peakIntensity = 0

            for record in dayRecords {
                let intensity = Int(record.intensity)
                totalIntensity += intensity
                peakIntensity = max(peakIntensity, intensity)
                moodCounts[MoodType.from(rawValue: record.moodType), default: 0] += 1
                for tagName in MoodDataManager.tagNamesFromRecord(record) {
                    tagCounts[tagName, default: 0] += 1
                }
            }

            return ConsultationReportDayAggregate(
                date: date,
                recordCount: dayRecords.count,
                averageIntensity: Double(totalIntensity) / Double(max(dayRecords.count, 1)),
                peakIntensity: peakIntensity,
                moodCounts: moodCounts,
                tagCounts: tagCounts
            )
        }

        guard !days.isEmpty else { return [] }

        let maxRecordCount = days.map(\.recordCount).max() ?? 0
        let maxPeakIntensity = days.map(\.peakIntensity).max() ?? 0
        let latestDate = days.map(\.date).max() ?? Date()
        var selected: [ConsultationReportDayAggregate] = []

        func appendIfNeeded(_ day: ConsultationReportDayAggregate) {
            guard !selected.contains(where: { $0.date == day.date }) else { return }
            selected.append(day)
        }

        days.sorted {
            if $0.recordCount != $1.recordCount { return $0.recordCount > $1.recordCount }
            if $0.peakIntensity != $1.peakIntensity { return $0.peakIntensity > $1.peakIntensity }
            return $0.date > $1.date
        }
        .prefix(1)
        .forEach(appendIfNeeded)

        days.sorted {
            if $0.peakIntensity != $1.peakIntensity { return $0.peakIntensity > $1.peakIntensity }
            if $0.averageIntensity != $1.averageIntensity {
                return $0.averageIntensity > $1.averageIntensity
            }
            return $0.date > $1.date
        }
        .prefix(1)
        .forEach(appendIfNeeded)

        if let latest = days.max(by: { $0.date < $1.date }) {
            appendIfNeeded(latest)
        }

        let remainingDays = days.sorted {
            if $0.recordCount != $1.recordCount { return $0.recordCount > $1.recordCount }
            if $0.peakIntensity != $1.peakIntensity { return $0.peakIntensity > $1.peakIntensity }
            if $0.averageIntensity != $1.averageIntensity {
                return $0.averageIntensity > $1.averageIntensity
            }
            return $0.date > $1.date
        }
        for day in remainingDays where selected.count < 3 {
            appendIfNeeded(day)
        }

        return selected.prefix(3).map { day in
            var reasons: [ConsultationReportDateHighlightReason] = []
            if day.recordCount == maxRecordCount {
                reasons.append(.mostRecords)
            }
            if day.peakIntensity == maxPeakIntensity {
                reasons.append(.highestIntensity)
            }
            if day.date == latestDate {
                reasons.append(.mostRecent)
            }
            if day.distinctMoodCount >= 2 {
                reasons.append(.mixedMoods)
            }

            let tagNames = day.tagCounts
                .sorted {
                    if $0.value != $1.value { return $0.value > $1.value }
                    return $0.key < $1.key
                }
                .prefix(3)
                .map { MoodDataManager.displayName(forTagName: $0.key) }

            return ConsultationReportDateHighlight(
                date: day.date,
                recordCount: day.recordCount,
                averageIntensity: day.averageIntensity,
                peakIntensity: day.peakIntensity,
                dominantMood: mostFrequentMood(in: day.moodCounts) ?? .neutral,
                reasons: Array(reasons.prefix(3)),
                tagNames: tagNames
            )
        }
    }

    private static func tagCategory(for tag: ActivityTag) -> TagCategory? {
        if let rawCategory = tag.category,
           let category = TagCategory(rawValue: rawCategory) {
            return category
        }
        guard let name = tag.name else { return nil }
        return PresetTag.category(for: name)
    }

    private static func mostFrequentMood(in counts: [MoodType: Int]) -> MoodType? {
        var result: MoodType?
        var highestCount = 0
        for mood in MoodType.allCases {
            let count = counts[mood] ?? 0
            if count > highestCount {
                highestCount = count
                result = mood
            }
        }
        return result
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
