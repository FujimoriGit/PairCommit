//
//  GlanceTests.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import Foundation
import Testing

struct GlanceTests {

    @Test("挑む人がビジョンを提出すると、見届ける人のウィジェットの承認待ちが1件になる")
    func proposedVisionAwaitsTheManagersApproval() throws {
        let (state, _) = try Self.paired().proposedVision()

        let glance = state.glance(for: .manager)

        #expect(glance == .awaitingApproval(1, partner: nil))
    }

    @Test("見届ける人のウィジェットの承認待ちには、完了報告を数え、採用待ちのタスクは数えない")
    func awaitingApprovalCountsReportsButNotProposals() throws {
        let (reported, _) = try Self.paired().activeVisionWithTask(in: .reported)
        let state = try reported.creatingTask(title: "起案", by: .player).state

        let glance = state.glance(for: .manager)

        #expect(glance == .awaitingApproval(1, partner: nil))
    }

    @Test("挑む人のウィジェットには、進行中のビジョンと未完了のタスクの数が出る")
    func playerSeesTheActiveVisionAndOpenTasks() throws {
        let (reported, _) = try Self.paired().activeVisionWithTask(in: .reported)
        let state = try reported.creatingTask(title: "走る", by: .manager).state
        let vision = try #require(state.activeVision)

        let glance = state.glance(for: .player)

        #expect(glance == .activeVision(vision, openTasks: 1))
    }

    @Test("ペアを組んでいないときは、ウィジェットに出すものが無い")
    func nothingIsShownBeforePairing() {
        let glance = PartnershipState().glance(for: .player)

        #expect(glance == nil)
    }
}

// MARK: - Private

private extension GlanceTests {
    static func paired() throws -> PartnershipState {
        try PartnershipState().establishingPairing(ownerRole: .manager)
    }
}
