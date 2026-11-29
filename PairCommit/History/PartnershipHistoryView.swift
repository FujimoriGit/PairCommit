//
//  PartnershipHistoryView.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/09/05
//

import Domain
import SwiftUI

struct PartnershipHistoryView: View {
    let state: PartnershipState
    let role: Role
    let linkPreviewing: any LinkPreviewing

    var body: some View {
        Screen(role: role) {
            content
        }
        .navigationTitle(.partnershipHistoryTitle)
    }
}

// MARK: - Private

private extension PartnershipHistoryView {
    @ViewBuilder
    var content: some View {
        if state.closedVisions.isEmpty {
            Placeholder(
                symbol: "clock.arrow.circlepath",
                title: String(localized: .partnershipHistoryEmptyTitle),
                message: String(localized: .partnershipHistoryEmptyMessage)
            )
        } else {
            ForEach(state.closedVisions) { closed in
                NavigationLink {
                    VisionHistoryView(
                        vision: closed.vision,
                        outcome: closed.outcome,
                        tasks: state.tasks(for: closed.id),
                        notes: state.history(on: .vision(closed.id)),
                        pairing: state.pairing,
                        role: role,
                        linkPreviewing: linkPreviewing
                    )
                } label: {
                    row(closed)
                }
                .buttonStyle(.choice)
            }
        }
    }

    func row(_ closed: ClosedVision) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(closed.vision.statement)
                    .font(.system(.headline, design: .rounded))
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text(closed.outcome.result)
                        .marker(closed.outcome.tint)
                    Text(.partnershipHistoryProposedOn(closed.vision.createdAt.formatted(Date.FormatStyle.yearMonthDay)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .card()
    }
}

#Preview("記録の一覧") {
    NavigationStack {
        PartnershipHistoryView(state: PartnershipState(visions: [
            .preview(status: .achieved, createdAt: .preview(daysLater: -40)),
            .preview(
                statement: "毎朝6時に起きて出社前に1時間勉強する",
                status: .abandoned,
                createdAt: .preview(daysLater: -160)
            )
        ]), role: .manager, linkPreviewing: OfflineLinkPreviews())
    }
}

#Preview("記録なし") {
    NavigationStack {
        PartnershipHistoryView(state: PartnershipState(), role: .manager, linkPreviewing: OfflineLinkPreviews())
    }
}
