//
//  MoodWidgetStyle.swift
//  moodlogWidget
//

import SwiftUI
import UIKit

enum MoodWidgetStyle {
    static let accentColor = Color(red: 0.424, green: 0.361, blue: 0.906)
    static let successColor = Color(red: 0.000, green: 0.722, blue: 0.580)
    static let warningColor = Color(red: 0.953, green: 0.612, blue: 0.071)
    static let infoColor = Color(red: 0.357, green: 0.561, blue: 0.725)
}

struct MoodWidgetBackgroundView: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)

            LinearGradient(
                colors: [
                    MoodWidgetStyle.accentColor.opacity(0.16),
                    Color.clear,
                    Color(red: 1.0, green: 0.85, blue: 0.24).opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(MoodWidgetStyle.accentColor.opacity(0.10))
                .frame(width: 150, height: 150)
                .blur(radius: 26)
                .offset(x: 62, y: -68)
        }
    }
}
