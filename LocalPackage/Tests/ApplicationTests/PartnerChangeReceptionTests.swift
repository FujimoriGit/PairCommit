//
//  PartnerChangeReceptionTests.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/10
//

import Application
import Domain
import Foundation
import Testing

@MainActor
struct PartnerChangeReceptionTests {

    @Test("アプリを開いているかにかかわらず、挑む人が完了を報告すると、見届ける人に完了報告が知らされる", arguments: [false, true])
    func reportIsToldToTheManager(isActive: Bool) async throws {
        let (before, taskID) = try Self.pairedWithTask()
        let synchronizer = InMemorySynchronizer(initialState: before)
        let notifications = RecordingPartnerActions()
        let session = PartnershipSession.make(
            saved: StubShare(isOwner: true, synchronizer: synchronizer),
            announcement: .recording(into: notifications, known: before)
        )
        await session.connect()
        try await synchronizer.save(try before.reportingTask(taskID, by: .player), replacing: before)

        _ = try await Self.reception().receive(in: session, isActive: isActive)

        #expect(notifications.notices == [PartnerActionNotice(action: .taskReported(taskID), message: "操作")])
    }

    @Test("アプリを開いていないときに挑む人が完了を報告すると、見届ける人のウィジェットの承認待ちが1件になる")
    func reportReachesTheManagersWidgetInTheBackground() async throws {
        let (before, taskID) = try Self.pairedWithTask()
        let synchronizer = InMemorySynchronizer(initialState: before)
        let session = PartnershipSession.make(saved: StubShare(isOwner: true, synchronizer: synchronizer))
        await session.connect()
        try await synchronizer.save(try before.reportingTask(taskID, by: .player), replacing: before)
        let glances = KeptGlance(nil)

        _ = try await Self.reception(glances: glances).receive(in: session, isActive: false)

        #expect(glances.current == .awaitingApproval(1, partner: nil))
    }

    @Test("アプリが終了したあとに起こされても、相手の操作が知らされる")
    func actionIsToldAfterTheAppWasTerminated() async throws {
        let (before, taskID) = try Self.pairedWithTask()
        let synchronizer = InMemorySynchronizer(initialState: before)
        try await synchronizer.save(try before.reportingTask(taskID, by: .player), replacing: before)
        let notifications = RecordingPartnerActions()
        let session = PartnershipSession.make(
            saved: StubShare(isOwner: true, synchronizer: synchronizer),
            announcement: .recording(into: notifications, known: before)
        )

        _ = try await Self.reception().receive(in: session, isActive: false)

        #expect(notifications.notices == [PartnerActionNotice(action: .taskReported(taskID), message: "操作")])
    }

    @Test("相手の変更の知らせが続けて届いても、同じ操作は1度しか知らされない")
    func consecutiveArrivalsTellTheActionOnce() async throws {
        let (before, taskID) = try Self.pairedWithTask()
        let synchronizer = InMemorySynchronizer(initialState: before)
        let notifications = RecordingPartnerActions()
        let session = PartnershipSession.make(
            saved: StubShare(isOwner: true, synchronizer: synchronizer),
            announcement: .recording(into: notifications, known: before)
        )
        await session.connect()
        try await synchronizer.save(try before.reportingTask(taskID, by: .player), replacing: before)
        let reception = Self.reception()

        async let first = reception.receive(in: session, isActive: false)
        async let second = reception.receive(in: session, isActive: false)
        _ = try await (first, second)

        #expect(notifications.notices == [PartnerActionNotice(action: .taskReported(taskID), message: "操作")])
    }

    @Test("相手の変更の知らせで起こされるのと同時にアプリを開くと、次の知らせが届いても、挑む人の完了報告は見届ける人に1度だけ知らされる")
    func openingTheAppWhileWokenTellsTheReportOnce() async throws {
        let (before, taskID) = try Self.pairedWithTask()
        let synchronizer = LateFirstStart(earlier: before, latest: try before.reportingTask(taskID, by: .player))
        let notifications = RecordingPartnerActions()
        let session = PartnershipSession.make(
            saved: StubShare(isOwner: true, synchronizer: synchronizer),
            announcement: .recording(into: notifications, known: before)
        )
        let reception = Self.reception()
        async let opened: Void = session.connect()
        async let woken = reception.receive(in: session, isActive: false)
        _ = try await (opened, woken)

        _ = try await reception.receive(in: session, isActive: false)

        #expect(notifications.notices == [PartnerActionNotice(action: .taskReported(taskID), message: "操作")])
    }

    @Test("招待リンクでペアを組み終えた直後に、アプリを開いたまま相手の変更の知らせが届いても、通知の許可を求める")
    func pairingAnewAsksForPermissionEvenIfAChangeArrivesFirst() async throws {
        let paired = try PartnershipState().establishingPairing(ownerRole: .manager)
        let permissions = PermissionRequests()
        let session = PartnershipSession.make(
            joined: StubShare(isOwner: true, synchronizer: InMemorySynchronizer(initialState: paired)),
            nudges: permissions
        )
        try session.accept(URL(fileURLWithPath: "/invitation"))
        await session.pairRemotely()

        _ = try await Self.reception().receive(in: session, isActive: true)

        #expect(permissions.count == 1)
    }
}

// MARK: - Private

private extension PartnerChangeReceptionTests {
    static func pairedWithTask() throws -> (state: PartnershipState, taskID: TaskItem.ID) {
        let drafted = try PartnershipState()
            .establishingPairing(ownerRole: .manager)
            .draftingVision(.init(statement: "s", doneCriteria: "c", deadline: nil, why: nil), by: .player)
        return try drafted.state
            .proposingVision(drafted.visionID, by: .player)
            .approvingVision(drafted.visionID, by: .manager)
            .creatingTask(title: "t", by: .manager)
    }

    static func reception(glances: any GlanceKeeping = KeptGlance(nil)) -> PartnerChangeReception {
        .init(nudges: SilentNudges(), glances: glances, nudgeMessage: { _, _ in "催促" })
    }
}

@MainActor
private final class PermissionRequests: NudgeNotifying {
    private(set) var count = 0

    func requestPermission() async {
        count += 1
    }

    func replace(with notices: [NudgeNotice], now: Date) async {}

    func withdrawAll() async {}
}

/// 最初の取得だけ少し遅れて返り、返すのは `earlier` の状態。
private actor LateFirstStart: PartnershipSyncing {
    private let earlier: PartnershipState
    private let stored: InMemorySynchronizer
    private var hasStarted = false

    init(earlier: PartnershipState, latest: PartnershipState) {
        self.earlier = earlier
        stored = InMemorySynchronizer(initialState: latest)
    }

    func start() async -> PartnershipState {
        guard !hasStarted else { return await stored.start() }
        hasStarted = true
        try? await Task.sleep(for: .milliseconds(50))
        return earlier
    }

    func load() async -> PartnershipState {
        await stored.load()
    }

    func save(_ state: PartnershipState, replacing base: PartnershipState) async throws(SyncFailure) {
        try await stored.save(state, replacing: base)
    }
}
