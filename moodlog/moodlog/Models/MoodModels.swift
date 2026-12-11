//
//  MoodModels.swift
//  moodlog
//
//  Created by deppon on 2026/6/26.
//  重构于 2026/7/29 — 删除二级情绪，精简一级情绪为核心大类（爱合并到开心）
//

import SwiftUI

// MARK: - 情绪类型
enum MoodType: String, CaseIterable, Codable, Sendable {
    case happy = "happy"       // 😊 开心
    case sad = "sad"           // 😢 难过
    case angry = "angry"       // 😠 生气
    case irritated = "irritated" // 😤 烦躁
    case anxious = "anxious"   // 😰 焦虑
    case neutral = "neutral"   // 😐 平淡
    case afraid = "afraid"     // 😨 害怕
    case tired = "tired"       // 😩 疲惫
    case relaxed = "relaxed"   // 😌 放松

    /// 安全初始化，兼容旧数据中已废弃的情绪类型
    static func from(rawValue: String?) -> MoodType {
        guard let value = rawValue, let type = MoodType(rawValue: value) else {
            return .neutral
        }
        return type
    }

    var emoji: String {
        switch self {
        case .happy: return "😊"
        case .sad: return "😢"
        case .angry: return "😠"
        case .irritated: return "😤"
        case .anxious: return "😰"
        case .neutral: return "😐"
        case .afraid: return "😨"
        case .tired: return "😩"
        case .relaxed: return "😌"
        }
    }

    var displayName: String {
        switch self {
        case .happy: return L.localized("mood.happy")
        case .sad: return L.localized("mood.sad")
        case .angry: return L.localized("mood.angry")
        case .irritated: return L.localized("mood.irritated")
        case .anxious: return L.localized("mood.anxious")
        case .neutral: return L.localized("mood.neutral")
        case .afraid: return L.localized("mood.afraid")
        case .tired: return L.localized("mood.tired")
        case .relaxed: return L.localized("mood.relaxed")
        }
    }

    var color: Color {
        switch self {
        case .happy: return Color(hex: "FFD93D").colorSchemeAdapted
        case .sad: return Color(hex: "5B8FB9").colorSchemeAdapted
        case .angry: return Color(hex: "FF4757").colorSchemeAdapted
        case .irritated: return Color(hex: "FF7A45").colorSchemeAdapted
        case .anxious: return Color(hex: "F39C12").colorSchemeAdapted
        case .neutral: return Color(hex: "95A5A6").colorSchemeAdapted
        case .afraid: return Color(hex: "8E44AD").colorSchemeAdapted
        case .tired: return Color(hex: "8D6E63").colorSchemeAdapted
        case .relaxed: return Color(hex: "2ECC71").colorSchemeAdapted
        }
    }

    /// Assets 中对应的表情图片名称
    var imageName: String {
        switch self {
        case .happy: return "happy"
        case .sad: return "sad"
        case .angry: return "angry"
        case .irritated: return "irritated"
        case .anxious: return "anxious"
        case .neutral: return "indifferent"
        case .afraid: return "scared"
        case .tired: return "tired"
        case .relaxed: return "relaxed"
        }
    }
}

/// 某类情绪在指定区间内的聚合信息
struct MoodDistributionDetail: Equatable {
    let count: Int
    let latestDate: Date
    let averageIntensity: Double
}

/// 情绪报告使用的纯值记录快照，可安全跨线程聚合。
struct MoodRecordSnapshot: Sendable {
    let id: UUID
    let date: Date
    let mood: MoodType
    let intensity: Int
    let tagNames: [String]
    let tagCategories: [TagCategory]
    let note: String?
}

/// 日历页一次后台查询返回的整月快照
struct CalendarMonthSnapshot {
    let dayRecordCounts: [Date: Int]
    let dayPrimaryMoods: [Date: MoodType]
    let dayAverageIntensities: [Date: Double]
    let moodDistributionDetails: [MoodType: MoodDistributionDetail]

    init(
        dayRecordCounts: [Date: Int] = [:],
        dayPrimaryMoods: [Date: MoodType] = [:],
        dayAverageIntensities: [Date: Double] = [:],
        moodDistributionDetails: [MoodType: MoodDistributionDetail] = [:]
    ) {
        self.dayRecordCounts = dayRecordCounts
        self.dayPrimaryMoods = dayPrimaryMoods
        self.dayAverageIntensities = dayAverageIntensities
        self.moodDistributionDetails = moodDistributionDetails
    }
}

/// 情绪分布判定的共用规则
enum MoodDistributionRule {
    /// 主情绪占比达到该阈值
    static let dominantShareThreshold: Double = 40
    /// 主情绪领先第二名的占比差值达到该阈值
    static let dominantLeadThreshold: Double = 10

    /// 是否存在明确主导情绪：主情绪占比 ≥ 40%，且领先第二名 ≥ 10 个百分点
    static func isClearlyDominant(topPercentage: Double, secondPercentage: Double?) -> Bool {
        guard let secondPercentage else { return true }
        return topPercentage >= dominantShareThreshold
            && topPercentage - secondPercentage >= dominantLeadThreshold
    }

    /// 是否属于情绪波动：没有明确主导情绪
    static func isSpread(topPercentage: Double, secondPercentage: Double?) -> Bool {
        !isClearlyDominant(topPercentage: topPercentage, secondPercentage: secondPercentage)
    }
}

/// 统一排序后的情绪分布统计
struct MoodDistributionStat: Identifiable, Hashable, Sendable {
    let mood: MoodType
    let count: Int
    let percentage: Double
    let latestDate: Date
    let averageIntensity: Double

    var id: MoodType { mood }
}

/// 月度卡片、回顾页与分享卡片共用的情绪排序实现
enum MoodDistributionRanker {
    static func rank(_ details: [MoodType: MoodDistributionDetail]) -> [MoodDistributionStat] {
        let total = details.values.reduce(0) { $0 + $1.count }
        guard total > 0 else { return [] }

        return details
            .map { mood, detail in
                MoodDistributionStat(
                    mood: mood,
                    count: detail.count,
                    percentage: Double(detail.count) / Double(total) * 100,
                    latestDate: detail.latestDate,
                    averageIntensity: detail.averageIntensity
                )
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count {
                    return lhs.count > rhs.count
                }
                if lhs.latestDate != rhs.latestDate {
                    return lhs.latestDate > rhs.latestDate
                }
                if lhs.averageIntensity != rhs.averageIntensity {
                    return lhs.averageIntensity > rhs.averageIntensity
                }
                return moodOrder(lhs.mood) < moodOrder(rhs.mood)
            }
    }

    private static func moodOrder(_ mood: MoodType) -> Int {
        MoodType.allCases.firstIndex(of: mood) ?? MoodType.allCases.count
    }
}

// MARK: - 情绪图书馆聚合模型

/// 一本情绪集的轻量统计信息
struct MoodBookStats: Identifiable, Hashable, Codable {
    let mood: MoodType
    let count: Int
    let averageIntensity: Double
    let latestDate: Date?

    var id: MoodType { mood }
}

// MARK: - 活动标签分类
enum TagCategory: String, CaseIterable, Codable, Sendable {
    case relationship = "relationship"   // 💔 情感关系
    case work = "work"                   // 💼 工作职场
    case family = "family"               // 👨‍👩‍👧 家庭关系
    case study = "study"                 // 📚 学业成长
    case health = "health"               // 🏃 身体健康
    case social = "social"               // 🎭 社交生活
    case finance = "finance"             // 💰 财务状况
    case lifeEvent = "lifeEvent"         // 🌍 生活事件

    var emoji: String {
        switch self {
        case .relationship: return "💔"
        case .work: return "💼"
        case .family: return "👨‍👩‍👧"
        case .study: return "📚"
        case .health: return "🏃"
        case .social: return "🎭"
        case .finance: return "💰"
        case .lifeEvent: return "🌍"
        }
    }

    var displayName: String {
        switch self {
        case .relationship: return L.localized("tagcat.relationship")
        case .work: return L.localized("tagcat.work")
        case .family: return L.localized("tagcat.family")
        case .study: return L.localized("tagcat.study")
        case .health: return L.localized("tagcat.health")
        case .social: return L.localized("tagcat.social")
        case .finance: return L.localized("tagcat.finance")
        case .lifeEvent: return L.localized("tagcat.lifeEvent")
        }
    }

    /// 该分类下的预设标签
    var presetTags: [PresetTag] {
        switch self {
        case .relationship:
            return [
                PresetTag(name: "热恋", emoji: "❤️‍🔥"),
                PresetTag(name: "结婚", emoji: "💍"),
                PresetTag(name: "纪念日", emoji: "💝"),
                PresetTag(name: "约会", emoji: "🌹"),
                PresetTag(name: "复合", emoji: "💞"),
                PresetTag(name: "表白", emoji: "💌"),
                PresetTag(name: "暗恋", emoji: "💕"),
                PresetTag(name: "异地恋", emoji: "✈️"),
                PresetTag(name: "冷战", emoji: "🧊"),
                PresetTag(name: "吵架了", emoji: "😤"),
                PresetTag(name: "被分手", emoji: "💔"),
                PresetTag(name: "想分手", emoji: "💔"),
                PresetTag(name: "想离婚", emoji: "💔"),
            ]
        case .work:
            return [
                PresetTag(name: "升职加薪", emoji: "🎉"),
                PresetTag(name: "入职", emoji: "🆕"),
                PresetTag(name: "团队协作", emoji: "🤝"),
                PresetTag(name: "摸鱼", emoji: "🐟"),
                PresetTag(name: "面试", emoji: "🏢"),
                PresetTag(name: "离职", emoji: "👋"),
                PresetTag(name: "绩效考核", emoji: "📋"),
                PresetTag(name: "加班", emoji: "💼"),
                PresetTag(name: "项目压力", emoji: "😰"),
                PresetTag(name: "同事冲突", emoji: "😤"),
                PresetTag(name: "被批评", emoji: "😞"),
            ]
        case .family:
            return [
                PresetTag(name: "陪伴家人", emoji: "🫶"),
                PresetTag(name: "家人支持", emoji: "❤️"),
                PresetTag(name: "家庭聚会", emoji: "🏠"),
                PresetTag(name: "父母催婚", emoji: "💍"),
                PresetTag(name: "家人生病", emoji: "😢"),
                PresetTag(name: "亲子冲突", emoji: "😠"),
            ]
        case .study:
            return [
                PresetTag(name: "获奖", emoji: "🏆"),
                PresetTag(name: "毕业", emoji: "🎓"),
                PresetTag(name: "学习突破", emoji: "💡"),
                PresetTag(name: "通过考试", emoji: "✅"),
                PresetTag(name: "考试焦虑", emoji: "😰"),
                PresetTag(name: "挂科", emoji: "😞"),
            ]
        case .health:
            return [
                PresetTag(name: "运动后", emoji: "💪"),
                PresetTag(name: "养生", emoji: "🍵"),
                PresetTag(name: "体检", emoji: "🩺"),
                PresetTag(name: "生理期", emoji: "🩹"),
                PresetTag(name: "失眠", emoji: "😰"),
                PresetTag(name: "生病", emoji: "🤒"),
                PresetTag(name: "身体疼痛", emoji: "😣"),
            ]
        case .social:
            return [
                PresetTag(name: "朋友聚会", emoji: "🎉"),
                PresetTag(name: "朋友出行", emoji: "🚗"),
                PresetTag(name: "新朋友", emoji: "👋"),
                PresetTag(name: "被误解", emoji: "😞"),
                PresetTag(name: "社交恐惧", emoji: "😰"),
                PresetTag(name: "被孤立", emoji: "😢"),
            ]
        case .finance:
            return [
                PresetTag(name: "财务自由", emoji: "🎉"),
                PresetTag(name: "发工资", emoji: "💰"),
                PresetTag(name: "理财", emoji: "📊"),
                PresetTag(name: "还贷压力", emoji: "🏦"),
                PresetTag(name: "投资亏损", emoji: "📉"),
                PresetTag(name: "缺钱", emoji: "😰"),
            ]
        case .lifeEvent:
            return [
                PresetTag(name: "旅行", emoji: "✈️"),
                PresetTag(name: "冥想", emoji: "🧘"),
                PresetTag(name: "阅读", emoji: "📖"),
                PresetTag(name: "散步", emoji: "🚶"),
                PresetTag(name: "听音乐", emoji: "🎵"),
                PresetTag(name: "看电影", emoji: "🎬"),
                PresetTag(name: "写日记", emoji: "📝"),
                PresetTag(name: "独处", emoji: "🤫"),
                PresetTag(name: "搬家", emoji: "🏠"),
                PresetTag(name: "天气季节", emoji: "🌤"),
            ]
        }
    }
}

// MARK: - 预设标签数据
struct PresetTag: Hashable {
    let name: String
    let emoji: String

    /// 本地化 key（用于 UI 展示；存储仍使用中文 name，保证数据兼容）
    var localizationKey: String? {
        Self.localizationKeys[name]
    }

    /// 展示名称：有翻译时显示翻译，否则回退到原名（自定义标签保持原样）
    var localizedName: String {
        guard let key = localizationKey else { return name }
        let localized = L.localized(key)
        return localized == key ? name : localized
    }

    /// 根据标签名查找对应emoji（遍历所有分类的预设标签）
    static func emoji(for name: String) -> String? {
        allPresetTags[name]
    }

    /// 所有预设标签的 名称→emoji 映射（懒加载缓存）
    private static let allPresetTags: [String: String] = {
        var map: [String: String] = [:]
        for category in TagCategory.allCases {
            for tag in category.presetTags {
                map[tag.name] = tag.emoji
            }
        }
        return map
    }()

    /// 根据标签名查找所属分类（预设标签）
    static func category(for name: String) -> TagCategory? {
        allPresetTagCategories[name]
    }

    /// 所有预设标签的 名称→分类 映射（懒加载缓存）
    private static let allPresetTagCategories: [String: TagCategory] = {
        var map: [String: TagCategory] = [:]
        for category in TagCategory.allCases {
            for tag in category.presetTags {
                map[tag.name] = category
            }
        }
        return map
    }()

    /// 预设标签 名称→本地化key 映射
    static let localizationKeys: [String: String] = [
        // 恋爱关系
        "热恋": "tag.preset.passionateLove",
        "结婚": "tag.preset.marriage",
        "纪念日": "tag.preset.anniversary",
        "约会": "tag.preset.date",
        "复合": "tag.preset.reconciliation",
        "表白": "tag.preset.confession",
        "暗恋": "tag.preset.crush",
        "异地恋": "tag.preset.longDistance",
        "冷战": "tag.preset.coldWar",
        "吵架了": "tag.preset.argument",
        "被分手": "tag.preset.brokenUp",
        "想分手": "tag.preset.wantToBreakUp",
        "想离婚": "tag.preset.wantDivorce",


        // 工作职场
        "升职加薪": "tag.preset.promotion",
        "入职": "tag.preset.newJob",
        "团队协作": "tag.preset.teamwork",
        "摸鱼": "tag.preset.slackingOff",
        "面试": "tag.preset.interview",
        "离职": "tag.preset.resignation",
        "绩效考核": "tag.preset.performanceReview",
        "加班": "tag.preset.overtime",
        "项目压力": "tag.preset.projectPressure",
        "同事冲突": "tag.preset.coworkerConflict",
        "被批评": "tag.preset.criticized",

        // 家庭关系
        "陪伴家人": "tag.preset.familyTime",
        "家人支持": "tag.preset.familySupport",
        "家庭聚会": "tag.preset.familyGathering",
        "父母催婚": "tag.preset.parentalPressure",
        "家人生病": "tag.preset.familyIllness",
        "亲子冲突": "tag.preset.parentChildConflict",

        // 学业成长
        "获奖": "tag.preset.award",
        "毕业": "tag.preset.graduation",
        "学习突破": "tag.preset.learningBreakthrough",
        "通过考试": "tag.preset.passedExam",
        "考试焦虑": "tag.preset.examAnxiety",
        "挂科": "tag.preset.failedExam",

        // 身体健康
        "运动后": "tag.preset.afterExercise",
        "养生": "tag.preset.wellness",
        "体检": "tag.preset.healthCheckup",
        "生理期": "tag.preset.period",
        "失眠": "tag.preset.insomnia",
        "生病": "tag.preset.illness",
        "身体疼痛": "tag.preset.bodyPain",

        // 社交生活
        "朋友聚会": "tag.preset.friendsGathering",
        "朋友出行": "tag.preset.friendsTrip",
        "新朋友": "tag.preset.newFriend",
        "被误解": "tag.preset.misunderstood",
        "社交恐惧": "tag.preset.socialAnxiety",
        "被孤立": "tag.preset.isolated",

        // 财务状况
        "财务自由": "tag.preset.financialFreedom",
        "发工资": "tag.preset.payday",
        "理财": "tag.preset.investing",
        "还贷压力": "tag.preset.loanPressure",
        "投资亏损": "tag.preset.investmentLoss",
        "缺钱": "tag.preset.shortOnMoney",

        // 生活事件
        "旅行": "tag.preset.travel",
        "冥想": "tag.preset.meditation",
        "阅读": "tag.preset.reading",
        "散步": "tag.preset.walk",
        "听音乐": "tag.preset.music",
        "看电影": "tag.preset.movie",
        "写日记": "tag.preset.journaling",
        "独处": "tag.preset.solitude",
        "搬家": "tag.preset.moving",
        "天气季节": "tag.preset.weather",
    ]
}

// MARK: - 情绪记录UI模型
struct MoodRecordUIModel: Identifiable {
    let id: UUID
    let moodType: MoodType
    let intensity: Int
    let tagNames: [String]
    let note: String?
    let createdAt: Date
}

// MARK: - Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6: // RGB
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 122, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    /// 返回适配深色模式的颜色（在深/浅模式下自动调整亮度）
    /// 使用 UIColor 桥接实现自动适配
    var colorSchemeAdapted: Color {
        Color(uiColor: UIColor { traitCollection in
            UIColor(self).resolvedColor(with: traitCollection)
        })
    }
}

// MARK: - Date Extension
extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }

    var endOfDay: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: startOfDay) ?? self
    }

    var startOfMonth: Date {
        let components = Calendar.current.dateComponents([.year, .month], from: self)
        return Calendar.current.date(from: components) ?? startOfDay
    }

    var startOfWeek: Date {
        let components = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: self)
        return Calendar.current.date(from: components) ?? startOfDay
    }

    var daysInMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: self)?.count ?? 30
    }

    var firstWeekdayOfMonth: Int {
        Calendar.current.component(.weekday, from: startOfMonth)
    }

    func isSameDay(as other: Date) -> Bool {
        Calendar.current.isDate(self, inSameDayAs: other)
    }

    var hour: Int {
        Calendar.current.component(.hour, from: self)
    }
}
