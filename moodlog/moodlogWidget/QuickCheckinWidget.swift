//
//  QuickCheckinWidget.swift
//  moodlogWidget
//

import SwiftUI
import UIKit
import WidgetKit

private struct QuickCheckinEntry: TimelineEntry {
    let date: Date
}

private struct QuickCheckinProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickCheckinEntry {
        QuickCheckinEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (QuickCheckinEntry) -> Void) {
        completion(QuickCheckinEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickCheckinEntry>) -> Void) {
        completion(Timeline(entries: [QuickCheckinEntry(date: Date())], policy: .never))
    }
}

struct QuickCheckinWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: MoodWidgetKind.quickCheckin, provider: QuickCheckinProvider()) { entry in
            QuickCheckinWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringKey("widget.quick_checkin.title"))
        .description(LocalizedStringKey("widget.quick_checkin.description"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct QuickCheckinWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: QuickCheckinEntry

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

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall:
            smallContent
        case .systemMedium:
            mediumContent
        default:
            largeContent
        }
    }

    private var smallContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(L.appDisplayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Image(systemName: "heart.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(MoodWidgetStyle.accentColor)
                    .padding(5)
                    .background(
                        Circle()
                            .fill(MoodWidgetStyle.accentColor.opacity(0.14))
                    )
            }

            smallMoodMosaic
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 1) {
                Text(L.localized("widget.quick_checkin.small_title"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Text(L.localized("widget.quick_checkin.small_subtitle"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(L.localized("widget.quick_checkin.small_accessibility")))
    }

    private var mediumContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                Text(L.localized("widget.quick_checkin.heading"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Image(systemName: "heart.fill")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(MoodWidgetStyle.accentColor)
                    .padding(5)
                    .background(
                        Circle()
                            .fill(MoodWidgetStyle.accentColor.opacity(0.14))
                    )
            }

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(Array(MoodType.allCases.prefix(5)), id: \.self) { mood in
                        mediumMoodLink(mood)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(Array(MoodType.allCases.dropFirst(5)), id: \.self) { mood in
                        mediumMoodLink(mood)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func mediumMoodLink(_ mood: MoodType) -> some View {
        Link(destination: MoodDeepLink.checkin(mood: mood)) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(mood.color.opacity(0.24))
                        .frame(width: 30, height: 30)

                    Image(mood.imageName)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 26, height: 26)
                }

                Text(mood.displayName)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .frame(width: 54, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(L.localized("widget.quick_checkin.accessibility", args: mood.displayName))
        )
    }

    private var smallMoodMosaic: some View {
        ZStack {
            moodSpotlight(.relaxed, imageSize: 34, circleSize: 42)
                .offset(x: -36, y: 6)

            moodSpotlight(.anxious, imageSize: 33, circleSize: 41)
                .offset(x: 36, y: 8)

            moodSpotlight(.happy, imageSize: 54, circleSize: 64)
                .offset(y: -2)
        }
    }

    private var largeContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L.localized("widget.quick_checkin.heading"))
                        .font(.headline.bold())
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(L.localized("widget.quick_checkin.subheading"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "heart.circle.fill")
                    .font(.title2)
                    .foregroundColor(MoodWidgetStyle.accentColor)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                spacing: 8
            ) {
                ForEach(MoodType.allCases, id: \.self) { mood in
                    moodLink(mood)
                }
            }
        }
    }

    private func moodLink(_ mood: MoodType) -> some View {
        return Link(destination: MoodDeepLink.checkin(mood: mood)) {
            VStack(spacing: 4) {
                moodSpotlight(mood, imageSize: 46, circleSize: 50)

                Text(mood.displayName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.94))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(mood.color.opacity(0.22), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(L.localized("widget.quick_checkin.accessibility", args: mood.displayName))
        )
    }

    private func moodSpotlight(
        _ mood: MoodType,
        imageSize: CGFloat,
        circleSize: CGFloat
    ) -> some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            mood.color.opacity(0.30),
                            mood.color.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Image(mood.imageName)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: imageSize, height: imageSize)
        }
        .frame(width: circleSize, height: circleSize)
    }
}
