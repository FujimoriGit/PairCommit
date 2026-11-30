//
//  NearbyPairingTests.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/03
//

import Application
import Domain
import Foundation
import Testing

@MainActor
struct NearbyPairingTests {

    @Test("自分の側でペアを保存する容量が足りなくても、相手の側でペアを保存して、ペアリングが完了する")
    func pairingCompletesOnThePartnersSideWhenYoursLacksSpace() async {
        let sharing = FakeSharing()
        sharing.failure = .storageFull
        let (pairing, channel, _) = Self.started(as: .manager, sharing: sharing)
        channel.receive(.received(Partner.choosing(.player)))
        #expect(await eventually { channel.sent.contains(Partner.handingOver(.manager)) })

        channel.receive(.received(Partner.savedPair))

        #expect(await eventually { pairing.phase == .done })
        #expect(pairing.outcome?.isOwner == false)
    }

    @Test("自分の側でペアを保存したときは、相手がそのペアに参加した時点でペアリングが完了する")
    func pairingCompletesOnceThePartnerJoins() async {
        let (pairing, channel, sharing) = Self.started(as: .manager)
        channel.receive(.received(Partner.choosing(.player)))
        #expect(await eventually { channel.sent.contains(sharing.url.absoluteString) })

        channel.receive(.received(Partner.acknowledgement))

        #expect(await eventually { pairing.phase == .done })
        #expect(pairing.outcome?.isOwner == true)
    }

    @Test("挑む人を選んだ側は、見届ける人を選んだ相手が保存したペアに参加して、ペアリングが完了する")
    func playerCompletesPairingByJoiningTheManagersPair() async {
        let (pairing, channel, sharing) = Self.started(as: .player)
        channel.receive(.received(Partner.choosing(.manager)))

        channel.receive(.received(sharing.url.absoluteString))

        #expect(await eventually { pairing.phase == .done })
    }

    @Test("見届ける人は、保存したペアを相手に送ったあとで近くの通信が切れても、相手がそのペアに参加していればペアリングが完了する")
    func managerCompletesPairingWhenDisconnectedAfterThePartnerJoins() async {
        let (pairing, channel, sharing) = Self.started(as: .manager)
        channel.receive(.received(Partner.choosing(.player)))
        #expect(await eventually { channel.sent.contains(sharing.url.absoluteString) })

        channel.receive(.disconnected)

        #expect(await eventually { pairing.phase == .done })
        #expect(pairing.outcome?.isOwner == true)
    }

    @Test("ペアを保存している途中でやめたら、ペアリングは完了せず、保存したペアは相手に送られない")
    func cancellingWhileSavingThePairNeitherCompletesPairingNorSendsThePair() async {
        let sharing = FakeSharing()
        sharing.hold()
        let (pairing, channel, _) = Self.started(as: .manager, sharing: sharing)
        channel.receive(.received(Partner.choosing(.player)))
        #expect(await eventually { sharing.isHeld })

        pairing.reset()
        sharing.release()

        #expect(await eventually { sharing.returnedCount == 1 })
        await Task.yield()
        #expect(pairing.outcome == nil)
        #expect(pairing.phase == .idle)
        #expect(!channel.sent.contains(sharing.url.absoluteString))
    }

    @Test("挑む人が相手の保存したペアに参加している途中でやめたら、そのペアへの参加は取り消される")
    func cancellingWhileJoiningThePartnersPairCancelsTheJoin() async {
        let (pairing, channel, sharing) = Self.started(as: .player)
        channel.receive(.received(Partner.choosing(.manager)))
        sharing.hold()
        channel.receive(.received(sharing.url.absoluteString))
        #expect(await eventually { sharing.isHeld })

        pairing.reset()
        sharing.release()

        #expect(await eventually { sharing.cancelledAccepts == 1 })
    }
}

// MARK: - Private

private extension NearbyPairingTests {
    /// 相手とつながったところまで進める。
    static func started(as role: Role, sharing: FakeSharing = .init()) -> (NearbyPairing, FakeChannel, FakeSharing) {
        let channels = FakeChannels()
        let pairing = NearbyPairing(
            sharing: sharing,
            failures: IgnoredFailures(),
            makeChannel: { channels.make() },
            partnerJoinCheckInterval: .milliseconds(1)
        )
        pairing.start(as: role)
        let channel = channels.made[0]
        channel.receive(.connected)
        return (pairing, channel, sharing)
    }
}

/// 相手の端末が送ってくる文字列。
private enum Partner {
    static let acknowledgement = "paircommit://ack"
    static let savedPair = "file:///partners-pair"

    static func choosing(_ role: Role) -> String {
        "paircommit://role/\(role.rawValue)"
    }

    static func handingOver(_ role: Role) -> String {
        "paircommit://hand-over/\(role.rawValue)"
    }
}

/// 開き直すたびに、新しい通信路を作る。
private final class FakeChannels {
    private(set) var made: [FakeChannel] = []

    func make() -> FakeChannel {
        let channel = FakeChannel()
        made.append(channel)
        return channel
    }
}

private final class FakeChannel: NearbyChannel {
    let events: AsyncStream<NearbyEvent>
    private(set) var sent: [String] = []

    private let continuation: AsyncStream<NearbyEvent>.Continuation
    private var isDisconnected = false

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func receive(_ event: NearbyEvent) {
        if case .disconnected = event {
            isDisconnected = true
        }
        continuation.yield(event)
    }

    func start() {}

    func stop() {
        continuation.finish()
    }

    func send(_ text: String) throws(PairingFailure) {
        guard !isDisconnected else { throw .disconnected }
        sent.append(text)
    }
}

/// 共有を作るのと参加するのを止めておける。その途中でやめた状況を作るために使う。
@MainActor
private final class FakeSharing: PartnershipSharing {
    nonisolated let url = URL(fileURLWithPath: "/share")
    var failure: PairingFailure?
    private(set) var returnedCount = 0
    private(set) var cancelledAccepts = 0

    private var held = false
    private var waiting: CheckedContinuation<Void, Never>?

    var isHeld: Bool {
        waiting != nil
    }

    func hold() {
        held = true
    }

    func release() {
        held = false
        waiting?.resume()
        waiting = nil
    }

    func makeShare(initialState: PartnershipState) async throws(PairingFailure) -> (url: URL, share: any PairedShare) {
        await wait()
        returnedCount += 1
        if let failure {
            throw failure
        }
        return (url, StubShare(isOwner: true))
    }

    func acceptShare(from url: URL) async throws(PairingFailure) -> any PairedShare {
        await wait()
        if Task.isCancelled {
            cancelledAccepts += 1
        }
        return StubShare(isOwner: false)
    }

    nonisolated func savedShare() -> (any PairedShare)? {
        nil
    }

    func remainingShare() async throws(PairingFailure) -> (any PairedShare)? {
        nil
    }

    nonisolated func declineRemainingShare() {}

    nonisolated func clearSavedShare() {}

    private func wait() async {
        if held {
            await withCheckedContinuation { waiting = $0 }
        }
    }
}
