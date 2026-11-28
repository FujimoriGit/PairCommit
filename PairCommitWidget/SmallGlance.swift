//
//  SmallGlance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import SwiftUI
import WidgetKit

struct SmallGlance: View {
    let glance: Glance
    let date: Date

    var body: some View {
        switch glance.role {
        case .manager:
            awaitingApproval
        case .player:
            if let active = glance.activeVision {
                activeVision(active)
            } else {
                GlanceMessage(
                    text: String(localized: .widgetNoActiveVision),
                    heading: String(localized: .widgetActiveVision),
                    role: .player
                )
            }
        }
    }
}

// MARK: - Private

private extension SmallGlance {
    var awaitingApproval: some View {
        VStack(alignment: .leading) {
            GlanceHeading(title: String(localized: .widgetAwaitingApproval), role: .manager)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(glance.awaitingApproval, format: .number)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                Text(.widgetCountUnit)
                    .font(.system(.headline, design: .rounded))
            }
            .foregroundStyle(Role.manager.accent)
            Spacer(minLength: 0)
            Text(glance.waitingLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    func activeVision(_ active: Glance.ActiveVision) -> some View {
        VStack(alignment: .leading) {
            GlanceHeading(title: String(localized: .widgetActiveVision), role: .player)
            Spacer(minLength: 0)
            Text(active.vision.statement)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .lineLimit(3)
            Spacer(minLength: 0)
            HStack {
                Text(active.vision.remainingText(at: date))
                    .foregroundStyle(Role.player.accent)
                Spacer(minLength: 4)
                Text(.widgetOpenTasks(active.openTasks))
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

#Preview("見届ける人の承認待ち", as: .systemSmall) {
    GlanceWidget()
} timeline: {
    GlanceEntry(date: .now, content: .glance(.previewManager))
    GlanceEntry(date: .now, content: .glance(.previewManagerIdle))
}

#Preview("挑む人の進行中のビジョン", as: .systemSmall) {
    GlanceWidget()
} timeline: {
    GlanceEntry(date: .now, content: .glance(.previewPlayer))
    GlanceEntry(date: .now, content: .glance(.previewPlayerIdle))
    GlanceEntry(date: .now, content: .unpaired)
}
