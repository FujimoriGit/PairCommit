//
//  GlancePreviews.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import Foundation

extension Glance {
    static var previewManager: Self {
        .init(role: .manager, partnerName: "花子", awaitingApproval: 2, activeVision: .preview, playerActivity: previewActivity)
    }

    static var previewManagerIdle: Self {
        .init(role: .manager, partnerName: "花子", awaitingApproval: 0, activeVision: nil, playerActivity: [])
    }

    static var previewPlayer: Self {
        .init(role: .player, partnerName: "太郎", awaitingApproval: 1, activeVision: .preview, playerActivity: previewActivity)
    }

    static var previewPlayerIdle: Self {
        .init(role: .player, partnerName: "太郎", awaitingApproval: 0, activeVision: nil, playerActivity: [])
    }

    static var previewActivity: [Date] {
        [0, 0, 0, 1, 3, 3, 4, 4, 4, 4, 6, 6, 6].compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
    }
}

extension Glance.ActiveVision {
    static var preview: Self {
        .init(
            vision: Vision(
                id: UUID(),
                statement: "半年で10kg痩せて健康診断オールA",
                doneCriteria: "健康診断の結果がすべてA",
                deadline: Calendar.current.date(byAdding: .day, value: 12, to: .now),
                why: nil,
                status: .active,
                createdAt: Calendar.current.date(byAdding: .day, value: -26, to: .now) ?? .now
            ),
            approvedTasks: 17,
            countedTasks: 25,
            openTasks: 3
        )
    }
}
