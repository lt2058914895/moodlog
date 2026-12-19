//
//  MoodLogWidgetBundle.swift
//  moodlogWidget
//

import SwiftUI
import WidgetKit

@main
struct MoodLogWidgetBundle: WidgetBundle {
    var body: some Widget {
        RecordSummaryWidget()
        QuickCheckinWidget()
    }
}
