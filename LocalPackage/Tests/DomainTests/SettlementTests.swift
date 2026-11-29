//
//  SettlementTests.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/29
//

import Domain
import Testing

struct SettlementTests {

    @Test("見届ける人の操作より先に挑む人の完了報告が保存されていたら、見届ける人に完了報告が知らされる")
    func reportSavedFirstIsToldToTheManager() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo.reportingTask(taskID, by: .player)
        let (created, _) = try todo.creatingTask(title: "u", by: .manager)

        let settlement = Settlement(
            saving: created,
            over: todo,
            failure: .outdated(latest: reported),
            unseen: .init(),
            role: .manager,
            attempts: 3
        )

        #expect(settlement.update?.actions == [.taskReported(taskID)])
    }

    @Test("見届ける人のビジョンの承認が保存できなかったら、挑む人がビジョンを提出したとは知らされない")
    func managerIsNotToldOfASubmissionWhenTheirApprovalIsNotSaved() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()
        let approved = try proposed.approvingVision(visionID, by: .manager)

        let settlement = Settlement(
            saving: approved,
            over: proposed,
            failure: .unavailable,
            unseen: .init(),
            role: .manager,
            attempts: 3
        )

        #expect(settlement.update == nil)
    }

    @Test("アプリを入れて初めて状態を受け取ったときは、相手の操作は知らされない")
    func nothingIsToldOnTheFirstReception() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo.reportingTask(taskID, by: .player)

        let update = PartnerUpdate(received: reported, since: nil, adding: .init(), to: .manager)

        #expect(update.actions.isEmpty)
    }
}
