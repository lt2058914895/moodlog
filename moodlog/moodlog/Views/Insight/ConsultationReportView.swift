//
//  ConsultationReportView.swift
//  moodlog
//
//  Free in-app emotion report with Pro export actions.
//

import SwiftUI
import UIKit

private enum ReportExportAction: String, CaseIterable, Identifiable {
    case save
    case share
    case print

    var id: String { rawValue }

    var title: String {
        switch self {
        case .save:
            return L.localized("report.export_save")
        case .share:
            return L.localized("report.export_share")
        case .print:
            return L.localized("report.export_print")
        }
    }

    var iconName: String {
        switch self {
        case .save:
            return "folder.badge.plus"
        case .share:
            return "square.and.arrow.up"
        case .print:
            return "printer"
        }
    }
}

private enum ReportExportError: LocalizedError {
    case presentationUnavailable

    var errorDescription: String? {
        L.localized("report.export_unavailable")
    }
}

private struct ReportExportOptionsSheet: View {
    let onSelect: (ReportExportAction) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L.localized("report.export_title"))
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(spacing: 0) {
                ForEach(ReportExportAction.allCases) { action in
                    Button {
                        onSelect(action)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: action.iconName)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(Color("AccentColor"))
                                .frame(width: 38, height: 38)
                                .background(Color("AccentColor").opacity(0.11))
                                .clipShape(Circle())

                            Text(action.title)
                                .font(.body.weight(.semibold))
                                .foregroundColor(.primary)

                            Spacer(minLength: 8)

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if action != ReportExportAction.allCases.last {
                        Divider()
                            .padding(.leading, 68)
                    }
                }
            }
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button {
                dismiss()
            } label: {
                Text(L.localized("report.export_cancel"))
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color("AccentColor"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(UIColor.systemGroupedBackground))
    }
}

@MainActor
private final class ReportDocumentPickerDelegate: NSObject, UIDocumentPickerDelegate {
    private let fileURL: URL
    private let onFinish: () -> Void
    private var didFinish = false

    init(fileURL: URL, onFinish: @escaping () -> Void) {
        self.fileURL = fileURL
        self.onFinish = onFinish
    }

    func documentPicker(
        _ controller: UIDocumentPickerViewController,
        didPickDocumentsAt urls: [URL]
    ) {
        finish()
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish()
    }

    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        onFinish()

        let fileURL = fileURL
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }
}

struct ConsultationReportView: View {
    private struct ReportLoadKey: Equatable {
        let range: ConsultationReportRange
        let startDate: Date
        let endDate: Date
        let retryID: Int
    }

    private enum CustomRangeField: String, Identifiable {
        case start
        case end

        var id: String { rawValue }

        var title: String {
            switch self {
            case .start: return L.localized("report.custom_start")
            case .end: return L.localized("report.custom_end")
            }
        }
    }

    private static let reportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static let compactDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter
    }()

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store: ProEntitlementStore

    @State private var selectedRange: ConsultationReportRange = .fourWeeks
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -27, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var editingCustomRangeField: CustomRangeField?
    @State private var draftCustomDate = Date()
    @State private var report: ConsultationReportSnapshot?
    @State private var sampleStatus: ConsultationReportSample?
    @State private var loadFailed = false
    @State private var loadRetryID = 0
    @State private var selectedNoteIDs: Set<UUID> = []
    @State private var showExportOptions = false
    @State private var showPaywall = false
    @State private var pendingSheetExportAction: ReportExportAction?
    @State private var pendingExportAction: ReportExportAction?
    @State private var isExporting = false
    @State private var errorTitle = L.localized("report.export_error_title")
    @State private var errorMessage: String?
    @State private var documentPickerDelegate: ReportDocumentPickerDelegate?

    private let service = ConsultationReportService()
    private let renderer = ConsultationReportPDFRenderer()

    @MainActor
    init(store: ProEntitlementStore? = nil) {
        self.store = store ?? .shared
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                rangePicker
                if selectedRange == .custom {
                    customRangeCard
                }

                if let report {
                    reportOverview(report)
                    trendSection(report)
                    moodSection(report)
                    tagSection(report)
                    patternSection(report)
                    domainSection(report)
                    timeSection(report)
                    dateHighlightSection(report)
                    questionSection(report)
                    noteSelection(report)
                    disclaimerSection
                } else if let sampleStatus {
                    insufficientSampleCard(sampleStatus)
                } else if loadFailed {
                    loadFailureCard
                } else {
                    loadingCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 36)
        }
        .background(Color(UIColor.systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let report, report.meetsMinimumSample {
                exportSection(report)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(.ultraThinMaterial)
            }
        }
        .navigationTitle(L.localized("report.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundColor(Color("AccentColor"))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
            }
        }
        .task(id: reportLoadKey) {
            await loadReport()
        }
        .sheet(
            isPresented: $showExportOptions,
            onDismiss: handleExportOptionsDismissal
        ) {
            ReportExportOptionsSheet { action in
                pendingSheetExportAction = action
                showExportOptions = false
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showPaywall, onDismiss: continueExportAfterPaywall) {
            ProPaywallView(store: store)
        }
        .alert(L.localized("report.export_error_title"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L.localized("checkin.alert_ok")) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var rangePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ConsultationReportRange.allCases) { range in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedRange = range
                        }
                    } label: {
                        Text(range.displayName)
                            .font(.subheadline.weight(selectedRange == range ? .bold : .medium))
                            .foregroundColor(selectedRange == range ? .white : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(
                                    selectedRange == range
                                        ? Color("AccentColor")
                                        : Color(UIColor.secondarySystemGroupedBackground)
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var customRangeCard: some View {
        VStack(spacing: 12) {
            customRangeRow(field: .start, date: customStart)

            Divider()

            customRangeRow(field: .end, date: customEnd)
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(14)
        .sheet(item: $editingCustomRangeField) { field in
            customRangeEditor(for: field)
        }
    }

    private func customRangeRow(field: CustomRangeField, date: Date) -> some View {
        Button {
            draftCustomDate = date
            editingCustomRangeField = field
        } label: {
            HStack(spacing: 12) {
                Text(field.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .frame(width: 44, alignment: .leading)

                Spacer(minLength: 12)

                Text(Self.reportDateFormatter.string(from: date))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                Image(systemName: "calendar")
                    .font(.caption)
                    .foregroundColor(Color("AccentColor"))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func customRangeEditor(for field: CustomRangeField) -> some View {
        NavigationStack {
            VStack(spacing: 16) {
                if field == .start {
                    ReportMonthCalendar(
                        selection: $draftCustomDate,
                        maximumDate: customEnd
                    )
                } else {
                    ReportMonthCalendar(
                        selection: $draftCustomDate,
                        minimumDate: customStart,
                        maximumDate: Date()
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .navigationTitle(field.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.localized("checkin.cancel")) {
                        editingCustomRangeField = nil
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.localized("checkin.alert_ok")) {
                        applyCustomRangeDate(for: field)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func applyCustomRangeDate(for field: CustomRangeField) {
        let selectedDate = Calendar.current.startOfDay(for: draftCustomDate)
        switch field {
        case .start:
            customStart = min(selectedDate, customEnd)
        case .end:
            customEnd = max(selectedDate, customStart)
        }
        editingCustomRangeField = nil
    }

    private func insufficientSampleCard(_ sample: ConsultationReportSample) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "hourglass")
                .font(.title2)
                .foregroundColor(Color("AccentColor"))

            Text(L.localized("report.not_ready_title"))
                .font(.headline)

            Text(String(
                format: L.localized("report.sample_progress"),
                sample.totalRecords,
                sample.activeDays,
                ConsultationReportSample.minimumRecords,
                ConsultationReportSample.minimumActiveDays
            ))
            .font(.subheadline)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 14) {
                sampleProgressRow(
                    title: L.localized("report.records"),
                    value: sample.totalRecords,
                    target: ConsultationReportSample.minimumRecords
                )
                sampleProgressRow(
                    title: L.localized("report.active_days"),
                    value: sample.activeDays,
                    target: ConsultationReportSample.minimumActiveDays
                )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.vertical, 30)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func sampleProgressRow(title: String, value: Int, target: Int) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(min(value, target)) / \(target)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundColor(.secondary)
            }
            ProgressView(value: Double(min(value, target)), total: Double(max(target, 1)))
                .tint(Color("AccentColor"))
        }
    }

    private func reportOverview(_ report: ConsultationReportSnapshot) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(L.appDisplayName)
                    .font(.caption.weight(.bold))
                    .foregroundColor(Color("AccentColor"))

                Text(L.localized("report.pdf_overview"))
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity)

                Text(dateRangeText(report))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Divider()

            Text(report.dominantDescription)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 16
            ) {
                metric(title: L.localized("report.pdf_records"), value: "\(report.totalRecords)")
                metric(title: L.localized("report.pdf_active_days"), value: "\(report.activeDays)")
                metric(
                    title: L.localized("report.pdf_avg_intensity"),
                    value: String(format: "%.1f", report.averageIntensity)
                )
                metric(title: L.localized("report.pdf_record_rate"), value: coverageText(report))
            }

            Text(String(
                format: L.localized("report.pdf_generated_note"),
                report.totalRecords,
                report.activeDays
            ))
            .font(.caption)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func metric(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func trendSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_trend"), icon: "waveform.path.ecg") {
            if !report.trend.isAvailable {
                Text(String(
                    format: L.localized("report.pdf_trend_insufficient"),
                    ConsultationReportTrend.minimumSegmentRecords,
                    ConsultationReportTrend.minimumSegmentActiveDays
                ))
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .top, spacing: 14) {
                    trendSegment(
                        label: L.localized("report.pdf_trend_first_half"),
                        segment: report.trend.firstHalf
                    )

                    Divider()

                    trendSegment(
                        label: L.localized("report.pdf_trend_second_half"),
                        segment: report.trend.secondHalf
                    )
                }

                Divider()

                let first = report.trend.firstHalf
                let second = report.trend.secondHalf
                VStack(spacing: 10) {
                    summaryRow(
                        title: L.localized("report.pdf_avg_intensity"),
                        value: String(format: "%.1f → %.1f", first.averageIntensity, second.averageIntensity)
                    )
                    summaryRow(
                        title: L.localized("report.pdf_trend_change"),
                        value: trendChangeText(second.averageIntensity - first.averageIntensity)
                    )
                    summaryRow(
                        title: L.localized("report.pdf_trend_mood"),
                        value: "\(first.dominantMood?.displayName ?? "-") → \(second.dominantMood?.displayName ?? "-")"
                    )
                }
            }
        }
    }

    private func trendSegment(
        label: String,
        segment: ConsultationReportTrendSegment
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            Text(compactDateRange(from: segment.startDate, to: segment.endDate))
                .font(.caption2)
                .foregroundColor(.secondary)
            HStack(spacing: 5) {
                Text(segment.dominantMood?.emoji ?? "")
                Text(segment.dominantMood?.displayName ?? L.localized("report.no_data"))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(String(
                format: L.localized("report.pdf_trend_meta"),
                segment.recordCount,
                segment.activeDays
            ))
            .font(.caption2)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }

    private func moodSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_moods"), icon: "chart.bar.fill") {
            let maxCount = max(report.moods.first?.count ?? 1, 1)
            ForEach(report.moods.prefix(6)) { mood in
                barRow(
                    label: "\(mood.mood.emoji) \(mood.mood.displayName)",
                    value: String(format: "%.0f%%", mood.percentage),
                    ratio: CGFloat(mood.count) / CGFloat(maxCount),
                    color: mood.mood.color
                )
            }
        }
    }

    private func tagSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_tags"), icon: "tag.fill") {
            let eligibleTags = report.tags.filter { $0.count >= 3 }
            if eligibleTags.isEmpty {
                emptySectionText(L.localized("report.pdf_not_enough_tags"))
            } else {
                let maxCount = max(eligibleTags.first?.count ?? 1, 1)
                ForEach(eligibleTags.prefix(6)) { tag in
                    barRow(
                        label: tag.displayName,
                        value: String(
                            format: L.localized("report.pdf_tag_value"),
                            tag.count,
                            tag.averageIntensity
                        ),
                        ratio: CGFloat(tag.count) / CGFloat(maxCount),
                        color: tag.dominantMood.color
                    )
                }
            }
        }
    }

    private func domainSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_domains"), icon: "square.grid.2x2.fill") {
            Text(L.localized("report.pdf_domains_caption"))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            let eligibleDomains = report.domains.filter { $0.count >= 2 }
            if eligibleDomains.isEmpty {
                emptySectionText(L.localized("report.pdf_domains_insufficient"))
            } else {
                let maxCount = max(eligibleDomains.first?.count ?? 1, 1)
                ForEach(eligibleDomains.prefix(5)) { domain in
                    barRow(
                        label: "\(domain.category.emoji) \(domain.displayName)",
                        value: String(
                            format: L.localized("report.pdf_domain_value"),
                            domain.count,
                            domain.averageIntensity
                        ),
                        ratio: CGFloat(domain.count) / CGFloat(maxCount),
                        color: domain.dominantMood.color
                    )
                }
            }
        }
    }

    private func timeSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_time_patterns"), icon: "clock.fill") {
            if !report.weekdays.isEmpty {
                Text(L.localized("report.weekday_label"))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                let maxWeekdayCount = max(report.weekdays.first?.count ?? 1, 1)
                ForEach(report.weekdays.prefix(7)) { weekday in
                    barRow(
                        label: weekday.name,
                        value: String(
                            format: L.localized("report.period_value"),
                            weekday.count,
                            weekday.averageIntensity
                        ),
                        ratio: CGFloat(weekday.count) / CGFloat(maxWeekdayCount),
                        color: Color("AccentColor")
                    )
                }
            }

            if !report.weekdays.isEmpty && !report.timeOfDays.isEmpty {
                Divider()
            }

            if !report.timeOfDays.isEmpty {
                Text(L.localized("report.time_of_day_label"))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                let maxTimeCount = max(report.timeOfDays.map(\.count).max() ?? 1, 1)
                ForEach(report.timeOfDays) { time in
                    barRow(
                        label: time.name,
                        value: String(
                            format: L.localized("report.period_value"),
                            time.count,
                            time.averageIntensity
                        ),
                        ratio: CGFloat(time.count) / CGFloat(maxTimeCount),
                        color: Color("InfoColor")
                    )
                }
            }
        }
    }

    private func patternSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_patterns"), icon: "sparkles") {
            if report.patterns.isEmpty {
                emptySectionText(L.localized("report.pattern_no_data"))
            } else {
                ForEach(Array(report.patterns.enumerated()), id: \.offset) { _, pattern in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(Color("AccentColor"))
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(pattern)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func dateHighlightSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_date_highlights"), icon: "calendar.badge.clock") {
            if report.dateHighlights.isEmpty {
                emptySectionText(L.localized("report.pdf_date_highlights_empty"))
            } else {
                ForEach(Array(report.dateHighlights.enumerated()), id: \.element.id) { index, highlight in
                    dateHighlightRow(highlight)
                    if index < report.dateHighlights.count - 1 {
                        Divider()
                    }
                }
            }
        }
    }

    private func dateHighlightRow(_ highlight: ConsultationReportDateHighlight) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(highlight.dominantMood.emoji)
                .font(.title2)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.reportDateFormatter.string(from: highlight.date))
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    if !highlight.reasons.isEmpty {
                        Text(highlight.reasons.map(\.displayName).joined(separator: " · "))
                            .font(.caption2)
                            .foregroundColor(Color("AccentColor"))
                            .multilineTextAlignment(.trailing)
                    }
                }

                Text(String(
                    format: L.localized("report.pdf_date_detail"),
                    highlight.dominantMood.displayName,
                    highlight.recordCount,
                    highlight.averageIntensity,
                    highlight.peakIntensity
                ))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                if !highlight.tagNames.isEmpty {
                    Text(String(
                        format: L.localized("report.pdf_date_tags"),
                        highlight.tagNames.joined(separator: " · ")
                    ))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func questionSection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.pdf_questions"), icon: "text.bubble.fill") {
            ForEach(Array(report.questions.enumerated()), id: \.offset) { index, question in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color("AccentColor")))
                    Text(question)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func noteSelection(_ report: ConsultationReportSnapshot) -> some View {
        reportSection(title: L.localized("report.notes_title"), icon: "note.text") {
            HStack {
                Text(L.localized("report.notes_hint"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(String(format: L.localized("report.notes_selected"), selectedNoteIDs.count))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            if report.recordsWithNotes.isEmpty {
                emptySectionText(L.localized("report.notes_empty"))
            } else {
                ForEach(report.recordsWithNotes.prefix(30)) { record in
                    Toggle(isOn: noteBinding(record.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(record.mood.emoji)
                                Text(record.mood.displayName)
                                    .font(.subheadline.bold())
                                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Text(record.note)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .tint(Color("AccentColor"))
                    if record.id != report.recordsWithNotes.prefix(30).last?.id {
                        Divider()
                    }
                }
            }
        }
    }

    private var disclaimerSection: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundColor(.secondary)
            Text(L.localized("report.pdf_disclaimer"))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }

    private func reportSection<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundColor(Color("AccentColor"))
                    .frame(width: 24, height: 24)
                    .background(Color("AccentColor").opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(title)
                    .font(.headline)
            }

            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func barRow(
        label: String,
        value: String,
        ratio: CGFloat,
        color: Color
    ) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(label)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(value)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(UIColor.tertiarySystemFill))
                    Capsule()
                        .fill(color.opacity(0.82))
                        .frame(width: max(proxy.size.width * min(max(ratio, 0.03), 1), 3))
                }
            }
            .frame(height: 7)
        }
    }

    private func emptySectionText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func exportSection(_ report: ConsultationReportSnapshot) -> some View {
        Button {
            showExportOptions = true
        } label: {
            HStack(spacing: 8) {
                if isExporting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "doc.badge.arrow.up")
                }
                Text(isExporting ? L.localized("report.export_preparing") : L.localized("report.export_cta"))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundColor(.white)
            .background(Color("AccentColor"))
            .cornerRadius(15)
        }
        .buttonStyle(.plain)
        .disabled(isExporting || !report.meetsMinimumSample)
        .accessibilityHint(L.localized("report.export_accessibility_hint"))
    }

    private var loadingCard: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(L.localized("report.loading"))
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var loadFailureCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundColor(Color("WarningColor"))
            Text(L.localized("report.load_error_title"))
                .font(.headline)
            Text(L.localized("report.load_error_message"))
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button {
                loadRetryID += 1
            } label: {
                Text(L.localized("report.retry"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
                    .background(Color("AccentColor"))
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private var reportLoadKey: ReportLoadKey {
        let range = selectedRange.dateRange(customStart: customStart, customEnd: customEnd)
        return ReportLoadKey(
            range: selectedRange,
            startDate: range.start,
            endDate: range.end,
            retryID: loadRetryID
        )
    }

    private func noteBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { selectedNoteIDs.contains(id) },
            set: { isSelected in
                if isSelected {
                    selectedNoteIDs.insert(id)
                } else {
                    selectedNoteIDs.remove(id)
                }
            }
        )
    }

    @MainActor
    private func loadReport() async {
        pendingExportAction = nil
        selectedNoteIDs = []
        report = nil
        sampleStatus = nil
        loadFailed = false
        let range = selectedRange.dateRange(customStart: customStart, customEnd: customEnd)

        do {
            let result = try await service.makeReport(startDate: range.start, endDate: range.end)
            try Task.checkCancellation()
            switch result {
            case .ready(let snapshot):
                report = snapshot
            case .insufficient(let sample):
                sampleStatus = sample
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
    }

    private func requestExport(
        _ action: ReportExportAction,
        report: ConsultationReportSnapshot
    ) {
        guard !isExporting, report.meetsMinimumSample else { return }

        if store.isPro {
            pendingExportAction = nil
            Task {
                await performExport(action, report: report)
            }
        } else {
            pendingExportAction = action
            showPaywall = true
        }
    }

    private func handleExportOptionsDismissal() {
        let action = pendingSheetExportAction
        pendingSheetExportAction = nil

        guard let action,
              let report,
              report.meetsMinimumSample else {
            return
        }

        requestExport(action, report: report)
    }

    private func continueExportAfterPaywall() {
        let action = pendingExportAction
        pendingExportAction = nil

        guard store.isPro,
              let action,
              let report,
              report.meetsMinimumSample else {
            return
        }

        Task {
            await performExport(action, report: report)
        }
    }

    @MainActor
    private func performExport(
        _ action: ReportExportAction,
        report: ConsultationReportSnapshot
    ) async {
        guard !isExporting else { return }
        isExporting = true
        defer { isExporting = false }

        var generatedURL: URL?
        do {
            let noteIDs = selectedNoteIDs
            let renderer = self.renderer
            let url = try await Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                return try renderer.render(
                    report: report,
                    selectedNoteIDs: noteIDs
                )
            }.value
            generatedURL = url
            try Task.checkCancellation()

            switch action {
            case .save:
                try presentDocumentPicker(for: url)
            case .share:
                let didPresent = presentShareSheet(items: [url]) {
                    Self.removeTemporaryFile(at: url)
                }
                guard didPresent else {
                    throw ReportExportError.presentationUnavailable
                }
            case .print:
                try presentPrintController(for: url)
            }
        } catch is CancellationError {
            if let generatedURL {
                Self.removeTemporaryFile(at: generatedURL)
            }
            return
        } catch {
            if let generatedURL {
                Self.removeTemporaryFile(at: generatedURL)
            }
            errorTitle = L.localized("report.export_error_title")
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func presentDocumentPicker(for url: URL) throws {
        guard let presenter = activeTopViewController() else {
            throw ReportExportError.presentationUnavailable
        }
        let picker = UIDocumentPickerViewController(
            forExporting: [url],
            asCopy: true
        )
        let coordinator = ReportDocumentPickerDelegate(fileURL: url) { [self] in
            documentPickerDelegate = nil
        }
        documentPickerDelegate = coordinator
        picker.delegate = coordinator
        picker.shouldShowFileExtensions = true
        presenter.present(picker, animated: true)
    }

    @MainActor
    private func presentPrintController(for url: URL) throws {
        guard UIPrintInteractionController.canPrint(url),
              let presenter = activeTopViewController() else {
            throw ReportExportError.presentationUnavailable
        }

        let controller = UIPrintInteractionController.shared
        controller.printingItem = url
        let completionHandler: (UIPrintInteractionController, Bool, Error?) -> Void = {
            [weak controller] _, _, _ in
            DispatchQueue.main.async {
                controller?.printingItem = nil
                Self.removeTemporaryFile(at: url)
            }
        }

        let didPresent: Bool
        if UIDevice.current.userInterfaceIdiom == .pad {
            didPresent = controller.present(
                from: CGRect(
                    x: presenter.view.bounds.midX,
                    y: presenter.view.bounds.midY,
                    width: 1,
                    height: 1
                ),
                in: presenter.view,
                animated: true,
                completionHandler: completionHandler
            )
        } else {
            didPresent = controller.present(
                animated: true,
                completionHandler: completionHandler
            )
        }

        if !didPresent {
            throw ReportExportError.presentationUnavailable
        }
    }

    private static func removeTemporaryFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    @MainActor
    private func activeTopViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let window = scene.keyWindow ?? scene.windows.first,
              var controller = window.rootViewController else {
            return nil
        }

        while let presented = controller.presentedViewController {
            controller = presented
        }
        return controller
    }

    private func dateRangeText(_ report: ConsultationReportSnapshot) -> String {
        let endInclusive = Calendar.current.date(
            byAdding: .day,
            value: -1,
            to: report.endDate
        ) ?? report.endDate
        return "\(Self.reportDateFormatter.string(from: report.startDate)) – \(Self.reportDateFormatter.string(from: endInclusive))"
    }

    private func compactDateRange(from startDate: Date, to exclusiveEndDate: Date) -> String {
        let endInclusive = Calendar.current.date(
            byAdding: .day,
            value: -1,
            to: exclusiveEndDate
        ) ?? exclusiveEndDate
        return "\(Self.compactDateFormatter.string(from: startDate))–\(Self.compactDateFormatter.string(from: endInclusive))"
    }

    private func coverageText(_ report: ConsultationReportSnapshot) -> String {
        String(
            format: "%.0f%%",
            Double(report.activeDays) / Double(max(report.periodDays, 1)) * 100
        )
    }

    private func trendChangeText(_ delta: Double) -> String {
        if abs(delta) < 0.3 {
            return L.localized("report.pdf_trend_stable")
        }
        if delta > 0 {
            return String(format: L.localized("report.pdf_trend_increase"), abs(delta))
        }
        return String(format: L.localized("report.pdf_trend_decrease"), abs(delta))
    }
}

private struct ReportMonthCalendar: View {
    @Binding var selection: Date

    let minimumDate: Date?
    let maximumDate: Date?

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @State private var displayedMonth: Date

    init(
        selection: Binding<Date>,
        minimumDate: Date? = nil,
        maximumDate: Date? = nil
    ) {
        _selection = selection
        self.minimumDate = minimumDate
        self.maximumDate = maximumDate

        let calendar = Calendar.autoupdatingCurrent
        let monthStart = calendar.dateInterval(of: .month, for: selection.wrappedValue)?.start
        _displayedMonth = State(initialValue: monthStart ?? selection.wrappedValue)
    }

    var body: some View {
        VStack(spacing: 14) {
            monthHeader
            weekdayHeader
            monthGrid
        }
    }

    private var monthHeader: some View {
        HStack(spacing: 12) {
            Button {
                moveMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(canMove(by: -1) ? Color("AccentColor") : .secondary.opacity(0.35))
            .disabled(!canMove(by: -1))
            .accessibilityLabel(L.localized("report.previous_month"))

            Spacer(minLength: 0)

            Text(monthTitle)
                .font(.headline)
                .monospacedDigit()

            Spacer(minLength: 0)

            Button {
                moveMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(canMove(by: 1) ? Color("AccentColor") : .secondary.opacity(0.35))
            .disabled(!canMove(by: 1))
            .accessibilityLabel(L.localized("report.next_month"))
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: gridColumns, spacing: 6) {
            ForEach(Array(orderedWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption2.weight(.medium))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 6) {
            ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                if let date {
                    dayButton(for: date)
                } else {
                    Color.clear
                        .frame(height: 36)
                }
            }
        }
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    }

    private var orderedWeekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let offset = max(calendar.firstWeekday - 1, 0)
        guard offset < symbols.count else { return symbols }
        return Array(symbols[offset...]) + Array(symbols[..<offset])
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("yMMMM")
        return formatter.string(from: displayedMonth)
    }

    private var monthDays: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth),
              let dayCount = calendar.range(of: .day, in: .month, for: interval.start)?.count else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leadingBlankCount = (firstWeekday - calendar.firstWeekday + 7) % 7
        var days = Array<Date?>(repeating: nil, count: leadingBlankCount)

        for offset in 0..<dayCount {
            days.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        return days
    }

    private func dayButton(for date: Date) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selection)
        let isEnabled = isSelectable(date)

        return Button {
            selection = calendar.startOfDay(for: date)
        } label: {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(Color("AccentColor"))
                }

                Text("\(calendar.component(.day, from: date))")
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundColor(
                        isSelected
                            ? .white
                            : (isEnabled ? .primary : .secondary.opacity(0.35))
                    )
            }
            .frame(height: 36)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(date.formatted(date: .long, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func moveMonth(by offset: Int) {
        guard canMove(by: offset),
              let target = calendar.date(byAdding: .month, value: offset, to: displayedMonth) else {
            return
        }

        withAnimation(.easeInOut(duration: 0.2)) {
            displayedMonth = target
        }
    }

    private func canMove(by offset: Int) -> Bool {
        guard let target = calendar.date(byAdding: .month, value: offset, to: displayedMonth),
              let interval = calendar.dateInterval(of: .month, for: target) else {
            return false
        }

        let firstDay = calendar.startOfDay(for: interval.start)
        let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end

        if let minimumDate,
           lastDay < calendar.startOfDay(for: minimumDate) {
            return false
        }
        if let maximumDate,
           firstDay > calendar.startOfDay(for: maximumDate) {
            return false
        }
        return true
    }

    private func isSelectable(_ date: Date) -> Bool {
        let day = calendar.startOfDay(for: date)
        if let minimumDate,
           day < calendar.startOfDay(for: minimumDate) {
            return false
        }
        if let maximumDate,
           day > calendar.startOfDay(for: maximumDate) {
            return false
        }
        return true
    }
}

#Preview {
    NavigationStack {
        ConsultationReportView()
    }
}
