//
//  GlanceProvider.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import Foundation
import Infrastructure
import OSLog
import WidgetKit

struct GlanceEntry: TimelineEntry {
    enum Content {
        case glance(Glance)
        case unpaired
        case unreadable
    }

    let date: Date
    let content: Content
}

struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry {
        .init(
            date: .now,
            content: .glance(.init(role: .manager, partnerName: nil, awaitingApproval: 2, activeVision: nil, playerActivity: []))
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(.init(date: .now, content: readContent()))
    }

    // 残り日数は日付が変わるたびに、期限切れは期限を過ぎたときに変わる。アプリが書き直すまで読み直さないので、その時刻の分を先に並べる。期限ちょうどはまだ期限切れではない。
    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date.now
        let content = readContent()
        let calendar = Calendar.current
        let midnights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let overdue: Date? = if case .glance(let glance) = content {
            glance.activeVision?.vision.deadline?.addingTimeInterval(1)
        } else {
            nil
        }
        let dates = ([now] + midnights + [overdue].compactMap { $0 }.filter { $0 > now }).sorted()
        completion(Timeline(entries: dates.map { GlanceEntry(date: $0, content: content) }, policy: .atEnd))
    }
}

// MARK: - Private

private extension GlanceProvider {
    func readContent() -> GlanceEntry.Content {
        do {
            return try SavedGlance().lastKept().map(GlanceEntry.Content.glance) ?? .unpaired
        } catch {
            Logger(subsystem: "com.fujimori.PairCommit", category: "widget").error("glance read: \(error, privacy: .public)")
            return .unreadable
        }
    }
}
