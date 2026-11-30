//
//  FeedbackTests.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/08
//

import Domain
import Foundation
import Testing

struct FeedbackTests {

    @Test("見届ける人が完了報告を差し戻すと、その理由がタスクの差し戻しの理由になる")
    func reasonForSendingBackBecomesTheTasksReturnReason() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo.reportingTask(taskID, by: .player)

        let returned = try reported.returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)

        let feedback = try #require(returned.feedback(on: .task(taskID)))
        #expect(feedback.judgment == .returned && feedback.body == "写真も付けてほしい")
    }

    @Test("見届ける人が理由を書いてタスクを取り消すと、その理由がタスクの取り消しの理由になる")
    func reasonForCancellingBecomesTheTasksCancellationReason() throws {
        let (proposed, taskID) = try PartnershipState().activeVisionWithTask(in: .proposed)

        let cancelled = try proposed.cancellingTask(taskID, feedback: "今のビジョンとは関係が薄い", by: .manager)

        let feedback = try #require(cancelled.feedback(on: .task(taskID)))
        #expect(feedback.judgment == .cancelled && feedback.body == "今のビジョンとは関係が薄い")
    }

    @Test("理由を書いて取り消したタスクを戻して採用したあと、見届ける人が理由を書かずに取り消すと、タスクに取り消しの理由は付かない")
    func earlierCancellationReasonDoesNotCarryOverToALaterCancellation() throws {
        let (proposed, taskID) = try PartnershipState().activeVisionWithTask(in: .proposed)
        let todo = try proposed
            .cancellingTask(taskID, feedback: "今のビジョンとは関係が薄い", by: .manager, now: Date(timeIntervalSince1970: 1))
            .restoringTask(taskID, by: .manager, now: Date(timeIntervalSince1970: 2))
            .adoptingTask(taskID, by: .manager, now: Date(timeIntervalSince1970: 3))

        let cancelled = try todo.cancellingTask(taskID, by: .manager, now: Date(timeIntervalSince1970: 4))

        #expect(cancelled.feedback(on: .task(taskID)) == nil)
    }

    @Test("挑む人が完了を報告し直しても、見届ける人が次に判断するまで差し戻しの理由は残る")
    func returnReasonRemainsUntilTheNextJudgment() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let returned = try todo
            .reportingTask(taskID, by: .player)
            .returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)

        let reportedAgain = try returned.reportingTask(taskID, by: .player)

        #expect(reportedAgain.feedback(on: .task(taskID))?.body == "写真も付けてほしい")
    }

    @Test("2回差し戻すと、あとで書いた理由がタスクの差し戻しの理由になる")
    func laterReasonBecomesTheReturnReason() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reportedAgain = try todo
            .reportingTask(taskID, by: .player)
            .returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)
            .reportingTask(taskID, by: .player)

        let returnedAgain = try reportedAgain.returningTask(taskID, feedback: "日付が写っていない", by: .manager)

        #expect(returnedAgain.feedback(on: .task(taskID))?.body == "日付が写っていない")
    }

    @Test("差し戻したあと、ひとことを書かずに承認すると、タスクには差し戻しの理由も承認のひとことも無い")
    func approvalWithoutWordsAfterReturnLeavesNoFeedback() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reportedAgain = try todo
            .reportingTask(taskID, by: .player)
            .returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)
            .reportingTask(taskID, by: .player)

        let approved = try reportedAgain.approvingTask(taskID, by: .manager)

        #expect(approved.feedback(on: .task(taskID)) == nil)
    }

    @Test("見届ける人がひとことを書いて承認すると、それがタスクの承認のひとことになる")
    func wordsOnApprovalBecomeTheTasksApprovalNote() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo.reportingTask(taskID, by: .player)

        let approved = try reported.approvingTask(taskID, feedback: "よく続けた", by: .manager)

        let feedback = try #require(approved.feedback(on: .task(taskID)))
        #expect(feedback.judgment == .approved && feedback.body == "よく続けた")
    }

    @Test("見届ける人がビジョンを差し戻すと、その理由がビジョンの差し戻しの理由になる")
    func reasonForSendingBackBecomesTheVisionsReturnReason() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()

        let returned = try proposed.rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)

        let feedback = try #require(returned.feedback(on: .vision(visionID)))
        #expect(feedback.judgment == .returned && feedback.body == "期限を決めてほしい")
    }

    @Test("挑む人がビジョンを出し直しても、見届ける人が判断するまで差し戻しの理由は残る")
    func visionReturnReasonRemainsAfterProposingAgain() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()
        let returned = try proposed.rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)

        let proposedAgain = try returned.proposingVision(visionID, by: .player)

        #expect(proposedAgain.feedback(on: .vision(visionID))?.body == "期限を決めてほしい")
    }

    @Test("見届ける人が出し直されたビジョンを承認すると、差し戻しの理由は無くなる")
    func approvingTheVisionClearsTheReturnReason() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()
        let proposedAgain = try proposed
            .rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)
            .proposingVision(visionID, by: .player)

        let approved = try proposedAgain.approvingVision(visionID, by: .manager)

        #expect(approved.feedback(on: .vision(visionID)) == nil)
    }

    @Test("差し戻されてから承認されたビジョンを見届ける人が達成にすると、記録には差し戻しの理由と書き込みが書いた順に並ぶ")
    func visionHistoryListsReturnReasonAndNotesInWrittenOrder() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()
        let approved = try proposed
            .rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)
            .proposingVision(visionID, by: .player)
            .approvingVision(visionID, by: .manager)
            .writingNote("1週目は3回歩いた", on: .vision(visionID), by: .player)

        let achieved = try approved.closingVision(visionID, as: .achieved, by: .manager)

        let history = achieved.history(on: .vision(visionID))
        #expect(history.map(\.note.body) == ["期限を決めてほしい", "1週目は3回歩いた"])
        #expect(history.map(\.judgment) == [.returned, nil])
    }

    @Test("差し戻しの理由は、やりとりに並ばない")
    func returnReasonIsNotPartOfTheExchange() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo
            .writingNote("進んでる？", on: .task(taskID), by: .manager)
            .reportingTask(taskID, by: .player)

        let returned = try reported.returningTask(taskID, feedback: "写真も付けてほしい", by: .manager)

        #expect(returned.exchange(on: .task(taskID)).map(\.body) == ["進んでる？"])
    }

    @Test("承認のひとことは、やりとりに並ばない")
    func approvalNoteIsNotPartOfTheExchange() throws {
        let (todo, taskID) = try PartnershipState().activeVisionWithTask()
        let reported = try todo
            .writingNote("進んでる？", on: .task(taskID), by: .manager)
            .reportingTask(taskID, by: .player)

        let approved = try reported.approvingTask(taskID, feedback: "よく続けた", by: .manager)

        #expect(approved.exchange(on: .task(taskID)).map(\.body) == ["進んでる？"])
    }

    @Test("どちらの判断か残っていない前の版のフィードバックは、タスクのやりとりに並ぶ")
    func earlierFeedbackWithoutJudgmentStaysInTheTasksExchange() {
        let subject = Note.Subject.task(UUID())
        let note = Note(
            id: UUID(),
            subject: subject,
            kind: .feedback(nil),
            author: .manager,
            number: 1,
            body: "a",
            writtenAt: Date()
        )

        let state = PartnershipState(notes: [note], lastNoteNumber: 1)

        #expect(state.exchange(on: subject).map(\.body) == ["a"])
    }

    @Test("どちらの判断か残っていない前の版のフィードバックは、ビジョンの差し戻しの理由になる")
    func earlierFeedbackOnAVisionBecomesTheReturnReason() throws {
        let (proposed, visionID) = try PartnershipState().proposedVision()
        let returned = try proposed.rejectingVision(visionID, feedback: "期限を決めてほしい", by: .manager)
        let note = Note(
            id: UUID(),
            subject: .vision(visionID),
            kind: .feedback(nil),
            author: .manager,
            number: 1,
            body: "期限を決めてほしい",
            writtenAt: Date()
        )

        let state = PartnershipState(visions: returned.visions, notes: [note], lastNoteNumber: 1)

        #expect(state.feedback(on: .vision(visionID))?.judgment == .returned)
    }

    @Test("どちらの判断か残っていない前の版のフィードバックを読める")
    func earlierFeedbackWithoutJudgmentCanBeRead() throws {
        let note = Note(
            id: UUID(),
            subject: .task(UUID()),
            kind: .feedback(.returned),
            author: .manager,
            number: 1,
            body: "a",
            writtenAt: Date()
        )
        var saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(note)) as? [String: Any])
        saved["judgment"] = nil

        let read = try JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: saved))

        #expect(read.kind == .feedback(nil))
    }

    @Test("フィードバックは、前の版のアプリが読める種類の名前で保存される")
    func feedbackIsSavedUnderTheKindNameEarlierVersionsRead() throws {
        let note = Note(
            id: UUID(),
            subject: .task(UUID()),
            kind: .feedback(.approved),
            author: .manager,
            number: 1,
            body: "a",
            writtenAt: Date()
        )

        let saved = try JSONEncoder().encode(note)

        let object = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        #expect(object["kind"] as? String == "feedback")
    }

    @Test("取り消しの理由は、保存して読み直しても取り消しの理由のまま")
    func cancellationReasonSurvivesSaving() throws {
        let note = Note.cancellationReason()

        let read = try JSONDecoder().decode(Note.self, from: JSONEncoder().encode(note))

        #expect(read.kind == .feedback(.cancelled))
    }

    @Test("前の版のアプリは、取り消しの理由を、どちらの判断か分からないフィードバックとして読む")
    func earlierVersionsReadCancellationReasonAsFeedbackWithoutJudgment() throws {
        var saved = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Note.cancellationReason())) as? [String: Any]
        )
        saved["cancels"] = nil

        let read = try JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: saved))

        #expect(read.kind == .feedback(nil))
    }
}

// MARK: - Private

private extension Note {
    static func cancellationReason() -> Self {
        .init(
            id: UUID(),
            subject: .task(UUID()),
            kind: .feedback(.cancelled),
            author: .manager,
            number: 1,
            body: "今回は見送る",
            writtenAt: Date()
        )
    }
}
