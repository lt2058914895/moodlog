//
//  ConsultationReportPDFRenderer.swift
//  moodlog
//
//  Renders a multi-page PDF without sending journal content off device.
//

import Foundation
import SwiftUI
import UIKit

private enum PDFPalette {
    static let ink = UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
    static let secondary = UIColor(red: 0.38, green: 0.39, blue: 0.41, alpha: 1)
    static let tertiary = UIColor(red: 0.58, green: 0.59, blue: 0.61, alpha: 1)
    static let divider = UIColor(red: 0.88, green: 0.88, blue: 0.90, alpha: 1)
    static let card = UIColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1)
    static let track = UIColor(red: 0.92, green: 0.92, blue: 0.94, alpha: 1)
    static let accent = UIColor(red: 0.35, green: 0.30, blue: 0.88, alpha: 1)
}

enum ConsultationReportPDFError: LocalizedError {
    case emptyReport
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyReport:
            return L.localized("report.error_empty")
        case .writeFailed(let detail):
            return String(format: L.localized("report.error_write"), detail)
        }
    }
}

final class ConsultationReportPDFRenderer {
    private let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
    private let margin: CGFloat = 48

    func render(
        report: ConsultationReportSnapshot,
        selectedNoteIDs: Set<UUID>
    ) throws -> URL {
        guard report.totalRecords > 0 else {
            throw ConsultationReportPDFError.emptyReport
        }

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: L.localized("report.title"),
            kCGPDFContextCreator as String: "MoodLog"
        ]

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let data = renderer.pdfData { context in
            let writer = PDFPageWriter(
                context: context,
                pageRect: pageRect,
                margin: margin
            )
            drawTitle(report: report, writer: writer)
            drawOverview(report: report, writer: writer)
            drawPatterns(report: report, writer: writer)
            drawDistribution(report: report, writer: writer)
            drawTriggers(report: report, writer: writer)
            drawQuestions(report: report, writer: writer)
            drawSelectedNotes(report: report, selectedIDs: selectedNoteIDs, writer: writer)
            drawDisclaimer(writer: writer)
            writer.closePage()
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        let filename = "MoodLog-Consultation-\(formatter.string(from: Date())).pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw ConsultationReportPDFError.writeFailed(error.localizedDescription)
        }
    }

    private func drawTitle(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        writer.draw(
            "MOODLOG",
            font: .systemFont(ofSize: 11, weight: .bold),
            color: PDFPalette.accent,
            spacingAfter: 5
        )
        writer.draw(
            L.localized("report.pdf_title"),
            font: .systemFont(ofSize: 30, weight: .bold),
            color: PDFPalette.ink,
            spacingAfter: 10
        )
        writer.draw(
            L.localized("report.pdf_subtitle"),
            font: .systemFont(ofSize: 13),
            color: PDFPalette.secondary,
            spacingAfter: 20
        )
        writer.draw(
            dateRangeText(report),
            font: .systemFont(ofSize: 12, weight: .medium),
            color: PDFPalette.secondary,
            spacingAfter: 22
        )
        writer.drawDivider(spacingAfter: 18)
    }

    private func drawOverview(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        writer.drawSectionTitle(L.localized("report.pdf_overview"))
        writer.draw(
            report.dominantDescription,
            font: .systemFont(ofSize: 18, weight: .semibold),
            color: PDFPalette.ink,
            spacingAfter: 14
        )

        let metrics = [
            (L.localized("report.pdf_records"), "\(report.totalRecords)"),
            (L.localized("report.pdf_active_days"), "\(report.activeDays)"),
            (L.localized("report.pdf_avg_intensity"), String(format: "%.1f", report.averageIntensity)),
            (L.localized("report.pdf_record_rate"), String(
                format: "%.0f%%",
                Double(report.activeDays) / Double(max(report.periodDays, 1)) * 100
            ))
        ]
        writer.drawMetricGrid(metrics)
        writer.draw(
            String(
                format: L.localized("report.pdf_generated_note"),
                report.totalRecords,
                report.activeDays
            ),
            font: .systemFont(ofSize: 11),
            color: PDFPalette.secondary,
            spacingAfter: 12
        )
    }

    private func drawPatterns(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        writer.drawSectionTitle(L.localized("report.pdf_patterns"))
        if report.patterns.isEmpty {
            writer.draw(
                L.localized("report.pattern_no_data"),
                font: .systemFont(ofSize: 12),
                color: PDFPalette.secondary,
                spacingAfter: 12
            )
            return
        }
        for pattern in report.patterns {
            writer.drawBullet(pattern)
        }
        writer.spacing(8)
    }

    private func drawDistribution(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        guard !report.moods.isEmpty else { return }
        writer.drawSectionTitle(L.localized("report.pdf_moods"))
        let maxCount = max(report.moods.first?.count ?? 1, 1)
        for mood in report.moods.prefix(6) {
            writer.drawBar(
                label: mood.mood.displayName,
                value: String(format: "%.0f%%", mood.percentage),
                ratio: CGFloat(mood.count) / CGFloat(maxCount),
                color: mood.mood.color.uiColor
            )
        }
        writer.spacing(10)
    }

    private func drawTriggers(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        writer.drawSectionTitle(L.localized("report.pdf_tags"))
        let eligibleTags = report.tags.filter { $0.count >= 3 }
        if eligibleTags.isEmpty {
            writer.draw(
                L.localized("report.pdf_not_enough_tags"),
                font: .systemFont(ofSize: 12),
                color: PDFPalette.secondary,
                spacingAfter: 12
            )
        } else {
            let maxCount = max(eligibleTags.first?.count ?? 1, 1)
            for tag in eligibleTags.prefix(6) {
                writer.drawBar(
                    label: tag.displayName,
                    value: String(format: L.localized("report.pdf_tag_value"), tag.count, tag.averageIntensity),
                    ratio: CGFloat(tag.count) / CGFloat(maxCount),
                    color: tag.dominantMood.color.uiColor
                )
            }
        }

        writer.drawSectionTitle(L.localized("report.pdf_time_patterns"))
        if !report.weekdays.isEmpty {
            writer.draw(
                String(
                    format: L.localized("report.pdf_weekday_summary"),
                    report.weekdays[0].name,
                    report.weekdays[0].count
                ),
                font: .systemFont(ofSize: 12),
                color: PDFPalette.ink,
                spacingAfter: 8
            )
        }
        if let time = report.timeOfDays.max(by: { $0.count < $1.count }) {
            writer.draw(
                String(
                    format: L.localized("report.pdf_time_summary"),
                    time.name,
                    time.count
                ),
                font: .systemFont(ofSize: 12),
                color: PDFPalette.ink,
                spacingAfter: 12
            )
        }
    }

    private func drawQuestions(report: ConsultationReportSnapshot, writer: PDFPageWriter) {
        writer.drawSectionTitle(L.localized("report.pdf_questions"))
        for (index, question) in report.questions.enumerated() {
            writer.drawNumbered(index + 1, text: question)
        }
        writer.spacing(10)
    }

    private func drawSelectedNotes(
        report: ConsultationReportSnapshot,
        selectedIDs: Set<UUID>,
        writer: PDFPageWriter
    ) {
        let selectedRecords = report.recordsWithNotes.filter { selectedIDs.contains($0.id) }
        guard !selectedRecords.isEmpty else { return }

        writer.drawSectionTitle(L.localized("report.pdf_selected_notes"))
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        for record in selectedRecords {
            writer.draw(
                "\(formatter.string(from: record.date)) · \(record.mood.displayName) · \(record.intensity)",
                font: .systemFont(ofSize: 11, weight: .semibold),
                color: PDFPalette.secondary,
                spacingAfter: 4
            )
            writer.draw(
                record.note,
                font: .systemFont(ofSize: 12),
                color: PDFPalette.ink,
                spacingAfter: 14
            )
        }
    }

    private func drawDisclaimer(writer: PDFPageWriter) {
        writer.drawDivider(spacingAfter: 10)
        writer.draw(
            L.localized("report.pdf_disclaimer"),
            font: .systemFont(ofSize: 10),
            color: PDFPalette.secondary,
            spacingAfter: 0
        )
    }

    private func dateRangeText(_ report: ConsultationReportSnapshot) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        let endInclusive = Calendar.current.date(byAdding: .day, value: -1, to: report.endDate) ?? report.endDate
        return "\(formatter.string(from: report.startDate)) – \(formatter.string(from: endInclusive))"
    }
}

private final class PDFPageWriter {
    private let context: UIGraphicsPDFRendererContext
    private let pageRect: CGRect
    private let margin: CGFloat
    private let footerHeight: CGFloat = 34
    private var cursorY: CGFloat = 0
    private var pageNumber = 0

    init(context: UIGraphicsPDFRendererContext, pageRect: CGRect, margin: CGFloat) {
        self.context = context
        self.pageRect = pageRect
        self.margin = margin
        beginPage()
    }

    func draw(
        _ text: String,
        font: UIFont,
        color: UIColor,
        spacingAfter: CGFloat
    ) {
        let width = pageRect.width - margin * 2
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 2
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        var remainingCharacters = Array(text)

        while !remainingCharacters.isEmpty {
            let remainingText = String(remainingCharacters)
            let bounding = (remainingText as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )
            let fullHeight = ceil(bounding.height)
            let availableHeight = pageRect.height - margin - footerHeight - cursorY

            if availableHeight < max(font.lineHeight + 2, 8) {
                finishPage()
                beginPage()
                continue
            }

            if fullHeight <= availableHeight {
                (remainingText as NSString).draw(
                    with: CGRect(x: margin, y: cursorY, width: width, height: fullHeight),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes,
                    context: nil
                )
                cursorY += fullHeight + spacingAfter
                return
            }

            let prefixLength = fittingPrefixLength(
                characters: remainingCharacters,
                maxHeight: availableHeight,
                width: width,
                attributes: attributes
            )
            guard prefixLength > 0 else {
                finishPage()
                beginPage()
                continue
            }

            let chunk = String(remainingCharacters.prefix(prefixLength))
            let chunkHeight = ceil((chunk as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            ).height)
            (chunk as NSString).draw(
                with: CGRect(x: margin, y: cursorY, width: width, height: chunkHeight),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )
            cursorY += chunkHeight
            remainingCharacters.removeFirst(prefixLength)
            while remainingCharacters.first?.isWhitespace == true {
                remainingCharacters.removeFirst()
            }
            finishPage()
            beginPage()
        }
    }

    func drawSectionTitle(_ text: String) {
        ensureSpace(42)
        draw(
            text,
            font: .systemFont(ofSize: 16, weight: .bold),
            color: PDFPalette.ink,
            spacingAfter: 10
        )
    }

    func drawBullet(_ text: String) {
        draw(
            "•  \(text)",
            font: .systemFont(ofSize: 12),
            color: PDFPalette.ink,
            spacingAfter: 7
        )
    }

    func drawNumbered(_ number: Int, text: String) {
        draw(
            "\(number).  \(text)",
            font: .systemFont(ofSize: 12),
            color: PDFPalette.ink,
            spacingAfter: 8
        )
    }

    func drawDivider(spacingAfter: CGFloat) {
        ensureSpace(1 + spacingAfter)
        context.cgContext.setFillColor(PDFPalette.divider.cgColor)
        context.cgContext.fill(CGRect(x: margin, y: cursorY, width: pageRect.width - margin * 2, height: 0.5))
        cursorY += 1 + spacingAfter
    }

    func drawMetricGrid(_ metrics: [(String, String)]) {
        let gap: CGFloat = 8
        let totalWidth = pageRect.width - margin * 2
        let cellWidth = (totalWidth - gap) / 2
        let cellHeight: CGFloat = 58
        let rows = Int(ceil(Double(metrics.count) / 2.0))
        ensureSpace(CGFloat(rows) * (cellHeight + gap) + 10)

        for (index, metric) in metrics.enumerated() {
            let column = index % 2
            let row = index / 2
            let rect = CGRect(
                x: margin + CGFloat(column) * (cellWidth + gap),
                y: cursorY + CGFloat(row) * (cellHeight + gap),
                width: cellWidth,
                height: cellHeight
            )
            let fillPath = UIBezierPath(roundedRect: rect, cornerRadius: 8)
            PDFPalette.card.setFill()
            fillPath.fill()

            (metric.1 as NSString).draw(
                at: CGPoint(x: rect.minX + 12, y: rect.minY + 9),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 19, weight: .bold),
                    .foregroundColor: PDFPalette.ink
                ]
            )
            (metric.0 as NSString).draw(
                at: CGPoint(x: rect.minX + 12, y: rect.minY + 36),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 9),
                    .foregroundColor: PDFPalette.secondary
                ]
            )
        }
        cursorY += CGFloat(rows) * (cellHeight + gap) + 8
    }

    func drawBar(label: String, value: String, ratio: CGFloat, color: UIColor) {
        ensureSpace(32)
        let availableWidth = pageRect.width - margin * 2
        let labelWidth: CGFloat = 118
        let valueWidth: CGFloat = 96
        let barWidth = max(availableWidth - labelWidth - valueWidth - 20, 20)

        (label as NSString).draw(
            in: CGRect(x: margin, y: cursorY + 2, width: labelWidth, height: 18),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: PDFPalette.ink
            ]
        )

        let trackRect = CGRect(
            x: margin + labelWidth,
            y: cursorY + 7,
            width: barWidth,
            height: 8
        )
        PDFPalette.track.setFill()
        UIBezierPath(roundedRect: trackRect, cornerRadius: 4).fill()

        let barRect = CGRect(
            x: trackRect.minX,
            y: trackRect.minY,
            width: max(4, trackRect.width * min(max(ratio, 0), 1)),
            height: trackRect.height
        )
        color.withAlphaComponent(0.82).setFill()
        UIBezierPath(roundedRect: barRect, cornerRadius: 4).fill()

        (value as NSString).draw(
            in: CGRect(
                x: trackRect.maxX + 8,
                y: cursorY + 2,
                width: valueWidth,
                height: 18
            ),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: PDFPalette.secondary
            ]
        )
        cursorY += 32
    }

    func spacing(_ points: CGFloat) {
        cursorY += points
    }

    func closePage() {
        finishPage()
    }

    private func ensureSpace(_ height: CGFloat) {
        let maxY = pageRect.height - margin - footerHeight
        if cursorY + height > maxY {
            finishPage()
            beginPage()
        }
    }

    private func beginPage() {
        context.beginPage()
        pageNumber += 1
        cursorY = margin
    }

    private func finishPage() {
        let footerY = pageRect.height - margin
        let footer = L.localized("report.pdf_footer")
        (footer as NSString).draw(
            at: CGPoint(x: margin, y: footerY),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 8),
                .foregroundColor: PDFPalette.tertiary
            ]
        )
        ("\(pageNumber)" as NSString).draw(
            at: CGPoint(x: pageRect.width - margin - 12, y: footerY),
            withAttributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .medium),
                .foregroundColor: PDFPalette.tertiary
            ]
        )
    }

    private func fittingPrefixLength(
        characters: [Character],
        maxHeight: CGFloat,
        width: CGFloat,
        attributes: [NSAttributedString.Key: Any]
    ) -> Int {
        guard characters.count > 1 else { return 0 }
        var lowerBound = 1
        var upperBound = characters.count - 1
        var best = 0

        while lowerBound <= upperBound {
            let candidate = (lowerBound + upperBound) / 2
            let text = String(characters.prefix(candidate))
            let height = ceil((text as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            ).height)

            if height <= maxHeight {
                best = candidate
                lowerBound = candidate + 1
            } else {
                upperBound = candidate - 1
            }
        }
        return best
    }
}

private extension Color {
    var uiColor: UIColor {
        UIColor(self)
    }
}
