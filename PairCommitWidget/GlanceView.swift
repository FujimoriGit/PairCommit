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

    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.content {
        case .glance(let glance) where family == .systemLarge:
            LargeGlance(glance: glance, date: entry.date)
        case .glance(let glance):
            SmallGlance(glance: glance, date: entry.date)
        case .unpaired:
            GlanceMessage(text: String(localized: .widgetUnpaired))
        case .unreadable:
            GlanceMessage(text: String(localized: .widgetUnreadable))
        }
    }
}

struct GlanceMessage: View {
    let text: String
    var heading: String?
    var role: Role?

    var body: some View {
        VStack(alignment: .leading) {
            if let heading, let role {
                GlanceHeading(title: heading, role: role)
            }
            Spacer(minLength: 0)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct GlanceHeading: View {
    let title: String
    let role: Role
    var lineLimit = 1

    var body: some View {
        Label(title, systemImage: role.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(role.accent)
            .lineLimit(lineLimit)
    }
}

extension Role {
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

extension Glance {
    var waitingLine: String {
        guard awaitingApproval > 0 else { return String(localized: .widgetNothingAwaiting) }
        return partnerName.map { String(localized: .widgetPartnerIsWaiting($0)) } ?? String(localized: .widgetSomeoneIsWaiting)
    }
}

extension Vision {
    func remainingText(at date: Date) -> String {
        switch countdown(at: date, in: .current) {
        case .unbounded: String(localized: .widgetNoDeadline)
        case .overdue: String(localized: .widgetOverdue)
        case .days(0, _): String(localized: .widgetDueToday)
        case .days(let days, _): String(localized: .widgetDaysLeft(days))
        }
    }
}
