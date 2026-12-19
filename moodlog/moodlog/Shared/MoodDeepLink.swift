//
//  MoodDeepLink.swift
//  moodlog
//

import Foundation

/// 主 App 与小组件共用的打卡深链。
enum MoodDeepLink {
    static let scheme = "moodlog"
    static let checkinHost = "checkin"

    static func checkin(mood: MoodType? = nil) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = checkinHost
        if let mood {
            components.queryItems = [
                URLQueryItem(name: "mood", value: mood.rawValue)
            ]
        }
        return components.url!
    }

    static func isCheckin(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == scheme else { return false }
        if url.host?.lowercased() == checkinHost { return true }
        return url.pathComponents.contains { $0.lowercased() == checkinHost }
    }

    static func mood(from url: URL) -> MoodType? {
        guard isCheckin(url),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let rawValue = components.queryItems?
                .first(where: { $0.name.lowercased() == "mood" })?
                .value
        else {
            return nil
        }
        return MoodType(rawValue: rawValue)
    }
}
