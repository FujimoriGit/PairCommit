//
//  GlanceView.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import SwiftUI
import WidgetKit

struct GlanceView: View {
    let entry: GlanceEntry

    var body: some View {
        switch entry.content {
        case .glance(.awaitingApproval(let count, let partner)):
            awaitingApproval(count, partner: partner)
        case .glance(.activeVision(let vision, let openTasks)):
            activeVision(vision, openTasks: openTasks)
        case .glance(.noActiveVision):
            message(String(localized: .widgetNoActiveVision), heading: String(localized: .widgetActiveVision), role: .player)
        case .unpaired:
            message(String(localized: .widgetUnpaired))
        case .unreadable:
            message(String(localized: .widgetUnreadable))
        }
    }
}

// MARK: - Private

private extension GlanceView {
    func awaitingApproval(_ count: Int, partner: String?) -> some View {
        VStack(alignment: .leading) {
            heading(String(localized: .widgetAwaitingApproval), role: .manager)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(count, format: .number)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                Text(.widgetCountUnit)
                    .font(.system(.headline, design: .rounded))
            }
            .foregroundStyle(Role.manager.accent)
            Spacer(minLength: 0)
            Text(waitingLine(count, partner: partner))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    func activeVision(_ vision: Vision, openTasks: Int) -> some View {
        VStack(alignment: .leading) {
            heading(String(localized: .widgetActiveVision), role: .player)
            Spacer(minLength: 0)
            Text(vision.statement)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .lineLimit(3)
            Spacer(minLength: 0)
            HStack {
                Text(remaining(of: vision))
                    .foregroundStyle(Role.player.accent)
                Spacer(minLength: 4)
                Text(.widgetOpenTasks(openTasks))
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    func message(_ text: String, heading title: String? = nil, role: Role? = nil) -> some View {
        VStack(alignment: .leading) {
            if let title, let role {
                heading(title, role: role)
            }
            Spacer(minLength: 0)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    func heading(_ title: String, role: Role) -> some View {
        Label(title, systemImage: role.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(role.accent)
            .lineLimit(1)
    }

    func waitingLine(_ count: Int, partner: String?) -> String {
        guard count > 0 else { return String(localized: .widgetNothingAwaiting) }
        return partner.map { String(localized: .widgetPartnerIsWaiting($0)) } ?? String(localized: .widgetSomeoneIsWaiting)
    }

    func remaining(of vision: Vision) -> String {
        switch vision.countdown(at: entry.date, in: .current) {
        case .unbounded: String(localized: .widgetNoDeadline)
        case .overdue: String(localized: .widgetOverdue)
        case .days(0, _): String(localized: .widgetDueToday)
        case .days(let days, _): String(localized: .widgetDaysLeft(days))
        }
    }
}

private extension Role {
    var accent: Color {
        switch self {
        case .manager: .indigo
        case .player: Color(.playerAccent)
        }
    }

    var symbol: String {
        switch self {
        case .manager: "binoculars.fill"
        case .player: "figure.run"
        }
    }
}

#Preview("見届ける人の承認待ち", as: .systemSmall) {
    GlanceWidget()
} timeline: {
    GlanceEntry(date: .now, content: .glance(.awaitingApproval(2, partner: "花子")))
    GlanceEntry(date: .now, content: .glance(.awaitingApproval(0, partner: "花子")))
}

#Preview("挑む人の進行中のビジョン", as: .systemSmall) {
    GlanceWidget()
} timeline: {
    GlanceEntry(
        date: .now,
        content: .glance(.activeVision(
            Vision(
                id: UUID(),
                statement: "半年で10kg痩せて健康診断オールA",
                doneCriteria: "健康診断の結果がすべてA",
                deadline: Calendar.current.date(byAdding: .day, value: 12, to: .now),
                why: nil,
                status: .active,
                createdAt: .now
            ),
            openTasks: 3
        ))
    )
    GlanceEntry(date: .now, content: .glance(.noActiveVision))
    GlanceEntry(date: .now, content: .unpaired)
}
