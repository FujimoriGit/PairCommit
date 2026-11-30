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

extension GlanceEntry.Content {
    var glance: Glance? {
        switch self {
        case .glance(let glance): glance
        case .unpaired, .unreadable: nil
        }
    }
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

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let content = readContent()
        let dates = Glance.refreshDates(showing: content.glance, after: .now, in: .current)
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
