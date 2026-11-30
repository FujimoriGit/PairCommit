//
//  PartnerActionTests.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/10
//

import Domain
import Foundation
import Testing

struct PartnerActionTests {

    @Test("挑む人がタスクの完了を報告すると、見届ける人に完了報告が知らされる")
    func reportByThePlayerIsToldToTheManager() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask()
        let after = try before.reportingTask(taskID, by: .player)

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions == [.taskReported(taskID)])
    }

    @Test("自分の操作は、自分には知らされない")
    func ownActionIsNotToldToOneself() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask()
        let after = try before.reportingTask(taskID, by: .player)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions.isEmpty)
    }

    @Test("この端末でペアを使い始めるときは、それまでに相手が行った操作は知らされない")
    func actionsBeforeTheDeviceStartsUsingThePairAreNotTold() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask()
        let after = try before.reportingTask(taskID, by: .player)

        let actions = after.partnerActions(since: nil, for: .manager)

        #expect(actions.isEmpty)
    }

    @Test("挑む人がビジョンを提出すると、見届ける人に提出が知らされる")
    func submittedVisionIsToldToTheManager() throws {
        let before = PartnershipState()
        let (after, visionID) = try before.proposedVision()

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions == [.visionProposed(visionID)])
    }

    @Test("見届ける人がビジョンを差し戻すと、挑む人に差し戻しと理由が一緒に知らされる")
    func returnedVisionIsToldToThePlayerWithTheReason() throws {
        let (before, visionID) = try PartnershipState().proposedVision()
        let after = try before.rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)
        let noteID = try #require(after.notes.first?.id)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.visionReturned(visionID, feedback: noteID)])
    }

    @Test("見届ける人がビジョンを承認すると、挑む人に承認が知らされる")
    func approvedVisionIsToldToThePlayer() throws {
        let (before, visionID) = try PartnershipState().proposedVision()
        let after = try before.approvingVision(visionID, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.visionApproved(visionID)])
    }

    @Test("見届ける人がビジョンを達成にすると、挑む人に達成が知らされる")
    func achievedVisionIsToldToThePlayer() throws {
        let (before, visionID) = try PartnershipState().activeVision()
        let after = try before.closingVision(visionID, as: .achieved, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.visionClosed(visionID, .achieved)])
    }

    @Test("挑む人がタスクを起案すると、見届ける人に起案が知らされる")
    func proposedTaskIsToldToTheManager() throws {
        let (before, _) = try PartnershipState().activeVision()
        let (after, taskID) = try before.creatingTask(title: "走る", by: .player)

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions == [.taskProposed(taskID)])
    }

    @Test("見届ける人がタスクの起案を採用すると、挑む人に採用が知らされる")
    func adoptedTaskIsToldToThePlayer() throws {
        let (active, _) = try PartnershipState().activeVision()
        let (before, taskID) = try active.creatingTask(title: "走る", by: .player)
        let after = try before.adoptingTask(taskID, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskAdopted(taskID)])
    }

    @Test("見届ける人がタスクの完了を承認すると、挑む人に承認が知らされる")
    func approvedTaskIsToldToThePlayer() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let before = try todo.reportingTask(taskID, by: .player)
        let after = try before.approvingTask(taskID, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskApproved(taskID, feedback: nil)])
    }

    @Test("見届ける人がタスクを追加すると、挑む人に追加が知らされる")
    func addedTaskIsToldToThePlayer() throws {
        let (before, _) = try PartnershipState().activeVision()
        let (after, taskID) = try before.creatingTask(title: "走る", by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskAdded(taskID)])
    }

    @Test("見届ける人が完了報告を差し戻すと、挑む人に差し戻しと理由が一緒に知らされる")
    func returnedReportIsToldToThePlayerWithTheReason() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let before = try todo.reportingTask(taskID, by: .player)
        let after = try before.returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)
        let noteID = try #require(after.notes.first?.id)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskReturned(taskID, feedback: noteID)])
    }

    @Test("見届ける人がタスクを取り消すと、挑む人に取り消しが知らされる")
    func cancelledTaskIsToldToThePlayer() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask()
        let after = try before.cancellingTask(taskID, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskCancelled(taskID, feedback: nil)])
    }

    @Test("見届ける人が理由を書いてタスクを取り消すと、挑む人には理由つきの取り消しだけが知らされる")
    func cancellationReasonIsToldWithTheCancellation() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask(in: .reported)
        let after = try before.cancellingTask(taskID, feedback: "今回は見送る", by: .manager)
        let noteID = try #require(after.notes.last?.id)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.taskCancelled(taskID, feedback: noteID)])
    }

    @Test("見届ける人が承認待ちで取り消したタスクを戻しても、見届ける人には何も知らされない")
    func restoredReportTellsTheManagerNothing() throws {
        let (reported, taskID) = try PartnershipState().activeVisionWithTask(in: .reported)
        let before = try reported.cancellingTask(taskID, feedback: "今回は見送る", by: .manager)
        let after = try before.restoringTask(taskID, by: .manager)

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions.isEmpty)
    }

    @Test("見届ける人がビジョンを閉じると、挑む人には閉じたことだけが知らされる")
    func closingVisionIsToldWithoutEachCancelledTask() throws {
        let (active, visionID) = try PartnershipState().activeVision()
        let before = try active.creatingTask(title: "走る", by: .manager).state
        let after = try before.closingVision(visionID, as: .abandoned, by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.visionClosed(visionID, .abandoned)])
    }

    @Test("挑む人がタスクに感情を付けると、見届ける人にその感情が知らされる")
    func reactionIsToldToTheManager() throws {
        let (before, taskID) = try PartnershipState().activeVisionWithTask()
        let after = try before.settingReaction(.uneasy, on: taskID, by: .player)

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions == [.reactionChanged(taskID, .uneasy)])
    }

    @Test("挑む人がタスクの感情を外しても、見届ける人には知らされない")
    func removedReactionIsNotTold() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let before = try todo.settingReaction(.angry, on: taskID, by: .player)
        let after = try before.settingReaction(nil, on: taskID, by: .player)

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions.isEmpty)
    }

    @Test("相手の操作が続けて届くと、それぞれが知らされる")
    func consecutiveActionsAreAllTold() throws {
        let (before, visionID) = try PartnershipState().proposedVision()
        let (after, taskID) = try before
            .approvingVision(visionID, by: .manager)
            .creatingTask(title: "走る", by: .manager)

        let actions = after.partnerActions(since: before, for: .player)

        #expect(actions == [.visionApproved(visionID), .taskAdded(taskID)])
    }

    @Test("別のペアの状態と比べると、何も知らされない")
    func stateOfAnotherPairTellsNothing() throws {
        let before = try PartnershipState().establishingPairing(ownerRole: .manager)
        let after = try PartnershipState().establishingPairing(ownerRole: .manager).proposedVision().state

        let actions = after.partnerActions(since: before, for: .manager)

        #expect(actions.isEmpty)
    }
}
