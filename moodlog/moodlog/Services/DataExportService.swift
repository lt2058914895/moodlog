//
//  DataExportService.swift
//  moodlog
//
//  阶段二：数据导出（CSV / JSON），为心理咨询辅助场景铺路
//

import Foundation

enum ExportFormat: String, CaseIterable {
    case csv
    case json

    var fileExtension: String { rawValue }
    var displayName: String {
        switch self {
        case .csv: return "CSV"
        case .json: return "JSON"
        }
    }
}

/// 数据导出服务：将情绪记录导出为 CSV / JSON 字符串
class DataExportService: ObservableObject {
    private let dataManager: any MoodDataManaging

    init(dataManager: any MoodDataManaging = MoodDataManager.shared) {
        self.dataManager = dataManager
    }

    /// 导出全部记录（按时间正序），返回字符串
    func exportAllRecords(format: ExportFormat) -> String {
        let records = dataManager.fetchRecords(from: Date.distantPast, to: Date()).sorted {
            ($0.createdAt ?? Date.distantPast) < ($1.createdAt ?? Date.distantPast)
        }
        switch format {
        case .csv: return toCSV(records)
        case .json: return toJSON(records)
        }
    }

    // MARK: - CSV

    private func toCSV(_ records: [MoodRecord]) -> String {
        var rows: [String] = []
        rows.append("\u{FEFF}" + L.localized("export.csv_header"))  // BOM 头，兼容 Excel
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        for r in records {
            let time = formatter.string(from: r.createdAt ?? Date())
            let mood = MoodType.from(rawValue: r.moodType).displayName
            let intensity = String(r.intensity)
            let tags = MoodDataManager.tagNamesFromRecord(r)
                .map { MoodDataManager.displayName(forTagName: $0) }
                .joined(separator: " | ")
            let note = (r.note ?? "").replacingOccurrences(of: "\n", with: " ")
            rows.append(csvRow(time, mood, intensity, tags, note))
        }
        return rows.joined(separator: "\n")
    }

    /// CSV 单行转义，并阻止表格软件把用户内容当作公式执行。
    private func csvRow(_ fields: String...) -> String {
        fields.map { f -> String in
            let escapedPrefix = "=+-@"
            let value = f.first.map { escapedPrefix.contains($0) } == true
                ? "'\(f)"
                : f
            if value.contains(",") || value.contains("\"") || value.contains("\n") {
                return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return value
        }.joined(separator: ",")
    }

    // MARK: - JSON

    private func toJSON(_ records: [MoodRecord]) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let dicts: [[String: Any]] = records.map { r in
            [
                "createdAt": formatter.string(from: r.createdAt ?? Date()),
                "moodType": r.moodType ?? "unknown",
                "intensity": r.intensity,
                "tags": MoodDataManager.tagNamesFromRecord(r),
                "note": r.note ?? ""
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: dicts, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }
}
