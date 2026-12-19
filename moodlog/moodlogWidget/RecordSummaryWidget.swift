//
//  RecordSummaryWidget.swift
//  moodlogWidget
//

import SwiftUI
import UIKit
import WidgetKit

private struct RecordSummaryEntry: TimelineEntry {
    let date: Date
    let snapshot: MoodWidgetSnapshot
}

private struct RecordSummaryProvider: TimelineProvider {
    private static let sample = MoodWidgetSnapshot(
        totalRecords: 128,
        lastRecordDate: Calendar.current.date(byAdding: .day, value: -2, to: Date()),
        latestMoodType: .happy,
        updatedAt: Date()
    )

    func placeholder(in context: Context) -> RecordSummaryEntry {
        RecordSummaryEntry(date: Date(), snapshot: Self.sample)
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (RecordSummaryEntry) -> Void
    ) {
        let snapshot = context.isPreview
            ? Self.sample
            : (MoodWidgetSnapshotStore.load() ?? .empty)
        completion(RecordSummaryEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<RecordSummaryEntry>) -> Void
    ) {
        let now = Date()
        let snapshot = MoodWidgetSnapshotStore.load() ?? .empty
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        var entries = [RecordSummaryEntry(date: now, snapshot: snapshot)]

        for dayOffset in 1...7 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: todayStart) else {
                continue
            }
            entries.append(RecordSummaryEntry(date: date, snapshot: snapshot))
        }

        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct RecordSummaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: MoodWidgetKind.recordSummary,
            provider: RecordSummaryProvider()
        ) { entry in
            RecordSummaryWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringKey("widget.record_summary.title"))
        .description(LocalizedStringKey("widget.record_summary.description"))
        .supportedFamilies([.systemSmall])
    }
}

private struct RecordSummaryWidgetView: View {
    let entry: RecordSummaryEntry

    var body: some View {
        Group {
            if #available(iOS 17.0, *) {
                content
                    .containerBackground(for: .widget) {
                        MoodWidgetBackgroundView()
                    }
            } else {
                content
                    .padding(12)
                    .background(MoodWidgetBackgroundView())
            }
        }
        .widgetURL(MoodDeepLink.checkin())
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            brandHeader

            Spacer(minLength: 4)

            HStack(alignment: .center, spacing: 4) {
                recentStatus

                Spacer(minLength: 2)

                summaryMascot
            }

            Spacer(minLength: 4)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(L.localized("widget.record_summary.total"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 2)

                Text("\(entry.snapshot.totalRecords)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.58)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var brandHeader: some View {
        HStack(spacing: 6) {
            Text(L.appDisplayName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .lineLimit(1)

            Spacer(minLength: 2)

            Image(systemName: "chart.bar.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(MoodWidgetStyle.accentColor)
                .padding(5)
                .background(
                    Circle()
                        .fill(MoodWidgetStyle.accentColor.opacity(0.14))
                )
        }
    }

    private var recentStatus: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle()
                    .fill(status.color)
                    .frame(width: 6, height: 6)

                Text(L.localized("widget.record_summary.recent"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Text(status.text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summaryMascot: some View {
        let mood = entry.snapshot.latestMoodType ?? .neutral

        return ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            MoodWidgetStyle.accentColor.opacity(0.26),
                            Color(red: 1.0, green: 0.85, blue: 0.24).opacity(0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(
                    color: MoodWidgetStyle.accentColor.opacity(0.12),
                    radius: 4,
                    x: 0,
                    y: 2
                )

            if entry.snapshot.totalRecords > 0 {
                Image(mood.imageName)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
            } else {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(MoodWidgetStyle.accentColor)
            }
        }
        .frame(width: 42, height: 42)
    }

    private var daysSinceLastRecord: Int? {
        guard let lastRecordDate = entry.snapshot.lastRecordDate else { return nil }
        let calendar = Calendar.current
        let lastDay = calendar.startOfDay(for: lastRecordDate)
        let currentDay = calendar.startOfDay(for: entry.date)
        let days = calendar.dateComponents([.day], from: lastDay, to: currentDay).day ?? 0
        return max(days, 0)
    }

    private var status: (text: String, color: Color) {
        guard entry.snapshot.totalRecords > 0, let days = daysSinceLastRecord else {
            return (
                L.localized("widget.record_summary.empty"),
                MoodWidgetStyle.accentColor
            )
        }

        if days == 0 {
            return (
                L.localized("widget.record_summary.today"),
                MoodWidgetStyle.successColor
            )
        }

        let text = days == 1
            ? L.localized("widget.record_summary.yesterday")
            : L.localized("widget.record_summary.days_ago", args: days)
        let color = days <= 3 ? MoodWidgetStyle.warningColor : MoodWidgetStyle.infoColor
        return (text, color)
    }
}
