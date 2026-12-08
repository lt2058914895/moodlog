//
//  ConsultationReportView.swift
//  moodlog
//
//  Pro report preview, note selection and on-device PDF export.
//

import SwiftUI

struct ConsultationReportView: View {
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

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store: ProEntitlementStore

    @State private var selectedRange: ConsultationReportRange = .fourWeeks
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -27, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var editingCustomRangeField: CustomRangeField?
    @State private var draftCustomDate = Date()
    @State private var report: ConsultationReportSnapshot?
    @State private var selectedNoteIDs: Set<UUID> = []
    @State private var generatedPDF: URL?
    @State private var isRendering = false
    @State private var errorMessage: String?
    @State private var showPaywall = false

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
                    summaryCard(report)
                    sampleGate(report)
                    previewInsight(report)
                    fullInsight(report)
                    noteSelection(report)
                    actionSection(report)
                } else {
                    loadingCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 48)
        }
        .background(Color(UIColor.systemGroupedBackground))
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
        .task {
            loadReport()
        }
        .onChange(of: selectedRange) { _ in
            loadReport()
        }
        .onChange(of: customStart) { _ in
            if selectedRange == .custom { loadReport() }
        }
        .onChange(of: customEnd) { _ in
            if selectedRange == .custom { loadReport() }
        }
        .onChange(of: selectedNoteIDs) { _ in
            generatedPDF = nil
        }
        .sheet(isPresented: $showPaywall) {
            ProPaywallView(store: store)
        }
        .alert(L.localized("checkin.alert_title"), isPresented: Binding(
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

    private func summaryCard(_ report: ConsultationReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(report.dominantDescription)
                        .font(.title3.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text(dateRangeText(report))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 12)
                moodIcons(report)
            }

            HStack(spacing: 0) {
                summaryMetric("\(report.totalRecords)", L.localized("report.records"))
                summaryDivider
                summaryMetric("\(report.activeDays)", L.localized("report.active_days"))
                summaryDivider
                summaryMetric(String(format: "%.1f", report.averageIntensity), L.localized("report.avg_intensity"))
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color("AccentColor").opacity(0.13),
                    Color("AccentLightColor").opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
    }

    private func moodIcons(_ report: ConsultationReportSnapshot) -> some View {
        HStack(spacing: -8) {
            ForEach(Array(report.moods.prefix(2).enumerated()), id: \.element.id) { index, mood in
                Image(mood.mood.imageName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: index == 0 ? 54 : 40, height: index == 0 ? 54 : 40)
            }
        }
    }

    private func summaryMetric(_ value: String, _ title: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Color(UIColor.separator).opacity(0.4))
            .frame(width: 1, height: 30)
    }

    private func sampleGate(_ report: ConsultationReportSnapshot) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: report.meetsMinimumSample ? "checkmark.seal.fill" : "info.circle.fill")
                .foregroundColor(report.meetsMinimumSample ? Color("SuccessColor") : Color("WarningColor"))
            Text(
                report.meetsMinimumSample
                    ? L.localized("report.sample_ready")
                    : L.localized("report.sample_insufficient")
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func previewInsight(_ report: ConsultationReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L.localized("report.preview_title"))
                    .font(.headline)
                Spacer()
                Text(L.localized("report.preview_badge"))
                    .font(.caption2.bold())
                    .foregroundColor(Color("AccentColor"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color("AccentColor").opacity(0.1)))
            }

            if let pattern = report.patterns.first {
                Text(pattern)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L.localized("report.pattern_no_data"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            ForEach(report.moods.prefix(3)) { mood in
                reportBar(
                    label: mood.mood.displayName,
                    trailing: String(format: "%.0f%%", mood.percentage),
                    ratio: mood.percentage / 100,
                    color: mood.mood.color
                )
            }
        }
        .padding(18)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func fullInsight(_ report: ConsultationReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L.localized("report.full_title"))
                    .font(.headline)
                Spacer()
                Image(systemName: "sparkles")
                    .foregroundColor(Color("AccentColor"))
            }

            if report.patterns.count > 1 {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(report.patterns.dropFirst().enumerated()), id: \.offset) { _, pattern in
                        HStack(alignment: .top, spacing: 8) {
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

            if !report.tags.isEmpty {
                Divider()
                Text(L.localized("report.tags_title"))
                    .font(.subheadline.bold())
                ForEach(report.tags.prefix(5)) { tag in
                    HStack {
                        Text(tag.displayName)
                            .font(.subheadline)
                        Spacer()
                        Text(String(format: L.localized("report.tag_meta"), tag.count, tag.dominantMood.displayName))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Divider()
            Text(L.localized("report.questions_title"))
                .font(.subheadline.bold())
            ForEach(Array(report.questions.enumerated()), id: \.offset) { index, question in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(index + 1).")
                        .font(.caption.bold())
                        .foregroundColor(Color("AccentColor"))
                    Text(question)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func noteSelection(_ report: ConsultationReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L.localized("report.notes_title"))
                    .font(.headline)
                Spacer()
                Text(String(format: L.localized("report.notes_selected"), selectedNoteIDs.count))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text(L.localized("report.notes_hint"))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if report.recordsWithNotes.isEmpty {
                Text(L.localized("report.notes_empty"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(report.recordsWithNotes.prefix(30)) { record in
                    Toggle(isOn: noteBinding(record.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(record.mood.emoji)
                                Text(record.mood.displayName)
                                    .font(.subheadline.bold())
                                Text(record.date, style: .date)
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
        .padding(18)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func actionSection(_ report: ConsultationReportSnapshot) -> some View {
        VStack(spacing: 10) {
            if let generatedPDF {
                ShareLink(
                    item: generatedPDF,
                    preview: SharePreview(
                        L.localized("report.share_title"),
                        image: Image(systemName: "doc.richtext")
                    )
                ) {
                    Label(L.localized("report.share_pdf"), systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color("SuccessColor"))
                        .cornerRadius(15)
                }
            }

            Button {
                guard report.meetsMinimumSample else { return }
                if store.isPro {
                    generatePDF(report)
                } else {
                    showPaywall = true
                }
            } label: {
                HStack(spacing: 8) {
                    if isRendering {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "doc.badge.arrow.up")
                    }
                    Text(
                        report.meetsMinimumSample
                            ? L.localized("report.generate_pdf")
                            : L.localized("report.wait_for_samples")
                    )
                    .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundColor(.white)
                .background(report.meetsMinimumSample ? Color("AccentColor") : Color.gray)
                .cornerRadius(15)
            }
            .disabled(!report.meetsMinimumSample || isRendering)
        }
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

    private func reportBar(label: String, trailing: String, ratio: Double, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .frame(width: 48, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.gray.opacity(0.09))
                    Capsule()
                        .fill(color.opacity(0.82))
                        .frame(width: max(6, proxy.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 9)
            Text(trailing)
                .font(.caption2.bold())
                .foregroundColor(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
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

    private func loadReport() {
        generatedPDF = nil
        selectedNoteIDs = []
        let range = selectedRange.dateRange(customStart: customStart, customEnd: customEnd)
        report = service.makeReport(startDate: range.start, endDate: range.end)
    }

    @MainActor
    private func generatePDF(_ report: ConsultationReportSnapshot) {
        guard !isRendering else { return }
        isRendering = true
        defer { isRendering = false }

        do {
            generatedPDF = try renderer.render(
                report: report,
                selectedNoteIDs: selectedNoteIDs
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func dateRangeText(_ report: ConsultationReportSnapshot) -> String {
        let endInclusive = Calendar.current.date(byAdding: .day, value: -1, to: report.endDate) ?? report.endDate
        return "\(Self.reportDateFormatter.string(from: report.startDate)) – \(Self.reportDateFormatter.string(from: endInclusive))"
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
