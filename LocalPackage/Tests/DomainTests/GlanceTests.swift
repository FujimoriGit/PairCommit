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

        #expect(glance?.awaitingApproval == 1)
    }

    @Test("見届ける人のウィジェットの承認待ちには、完了報告を数え、採用待ちのタスクは数えない")
    func awaitingApprovalCountsReportsButNotProposals() throws {
        let (reported, _) = try Self.paired().activeVisionWithTask(in: .reported)
        let state = try reported.creatingTask(title: "起案", by: .player).state

        let glance = state.glance(for: .manager)

        #expect(glance?.awaitingApproval == 1)
    }

    @Test("挑む人のウィジェットの未完了の件数には、承認待ちのタスクを数えない")
    func playersOpenTaskCountLeavesOutTasksAwaitingApproval() throws {
        let (reported, _) = try Self.paired().activeVisionWithTask(in: .reported)
        let state = try reported.creatingTask(title: "走る", by: .manager).state

        let glance = state.glance(for: .player)

        #expect(glance?.activeVision?.openTasks == 1)
    }

    @Test("ペアを組んでいないときは、ウィジェットに出すものが無い")
    func nothingIsShownBeforePairing() {
        let glance = PartnershipState().glance(for: .player)

        #expect(glance == nil)
    }

    @Test("挑む人がタスクを起案し、完了を報告し、書き込むと、その日の挑む人の動いた回数が3回になる")
    func proposingReportingAndWritingCountAsThePlayersActivity() throws {
        let (active, _) = try Self.paired().activeVision()
        let (proposed, proposal) = try active.creatingTask(title: "起案", by: .player, now: Self.day(0))
        let (todo, taskID) = try proposed.creatingTask(title: "走る", by: .manager, now: Self.day(0))
        let state = try todo
            .reportingTask(taskID, by: .player, now: Self.day(0, hoursLater: 1))
            .writingNote("走った", on: .task(proposal), by: .player, now: Self.day(0, hoursLater: 2))
        let glance = try #require(state.glance(for: .manager))

        let activity = glance.dailyActivity(days: 1, endingAt: Self.day(0, hoursLater: 3), in: Self.utc)

        #expect(activity == [3])
    }

    @Test("見届ける人がタスクを足しても書き込んでも、挑む人の動いた回数は増えない")
    func managersActionsAreNotThePlayersActivity() throws {
        let (active, _) = try Self.paired().activeVision()
        let (created, taskID) = try active.creatingTask(title: "走る", by: .manager, now: Self.day(0))
        let state = try created.writingNote("今日は走った？", on: .task(taskID), by: .manager, now: Self.day(0))
        let glance = try #require(state.glance(for: .manager))

        let activity = glance.dailyActivity(days: 1, endingAt: Self.day(0, hoursLater: 1), in: Self.utc)

        #expect(activity == [0])
    }

    @Test("動いた回数は、今日を最後に古い日から並ぶ")
    func dailyActivityEndsWithToday() throws {
        let (active, _) = try Self.paired().activeVision()
        let (created, taskID) = try active.creatingTask(title: "走る", by: .manager, now: Self.day(-2))
        let state = try created
            .reportingTask(taskID, by: .player, now: Self.day(-2))
            .writingNote("走った", on: .task(taskID), by: .player, now: Self.day(0))
        let glance = try #require(state.glance(for: .player))

        let activity = glance.dailyActivity(days: 3, endingAt: Self.day(0, hoursLater: 1), in: Self.utc)

        #expect(activity == [1, 0, 1])
    }

    @Test("8日より前に動いた時刻は、挑む人が次に動いたときに残らなくなる")
    func activityOlderThanEightDaysIsDropped() throws {
        let (active, _) = try Self.paired().activeVision()
        let (created, taskID) = try active.creatingTask(title: "走る", by: .manager, now: Self.day(-9))
        let old = try created.reportingTask(taskID, by: .player, now: Self.day(-9))

        let state = try old.writingNote("走った", on: .task(taskID), by: .player, now: Self.day(0))

        #expect(state.playerActivity == [Self.day(0)])
    }
}

// MARK: - Private

private extension GlanceTests {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    static func paired() throws -> PartnershipState {
        try PartnershipState().establishingPairing(ownerRole: .manager)
    }

    static func day(_ offset: Int, hoursLater hours: Int = 0) -> Date {
        Date(timeIntervalSinceReferenceDate: 799_977_600 + Double(offset) * 86_400 + Double(hours) * 3_600)
    }
}
