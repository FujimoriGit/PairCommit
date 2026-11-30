//
//  NearbyPairing.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/03
//

import Domain
import Foundation
import Observation

/// 近くにいる相手と、ペアの入った共有を受け渡す。
@MainActor
@Observable
public final class NearbyPairing {
    public typealias Phase = NearbyHandshake.Phase
    public typealias Failure = NearbyHandshake.Failure

    public private(set) var outcome: (any PairedShare)?

    private let sharing: any PartnershipSharing
    private let failures: any FailureRecording
    private let makeChannel: @MainActor () -> any NearbyChannel
    private let partnerJoinCheckInterval: Duration
    private var handshake: NearbyHandshake?
    private var channel: (any NearbyChannel)?
    private var eventTask: Task<Void, Never>?
    private var shareTask: Task<Void, Never>?
    private var preparing: Task<Result<(url: URL, share: any PairedShare), PairingFailure>, Never>?

    /// - Parameter partnerJoinCheckInterval: 招待の URL を渡したあとに近くの通信が切れたとき、相手が参加したかを確かめ直す間隔。
    public init(
        sharing: any PartnershipSharing,
        failures: any FailureRecording,
        makeChannel: @escaping @MainActor () -> any NearbyChannel,
        partnerJoinCheckInterval: Duration = .seconds(3)
    ) {
        self.sharing = sharing
        self.failures = failures
        self.makeChannel = makeChannel
        self.partnerJoinCheckInterval = partnerJoinCheckInterval
    }

    public var phase: Phase {
        handshake?.phase ?? .idle
    }

    public func start(as role: Role) {
        guard handshake == nil else { return }
        advance(to: .init(role: role))
    }

    public func reset() {
        tearDown()
        outcome = nil
        handshake = nil
    }
}

// MARK: - Private

private extension NearbyPairing {
    static func initialState(ownerRole: Role) throws(PairingFailure) -> PartnershipState {
        do throws(PairingEstablishmentError) {
            return try PartnershipState().establishingPairing(ownerRole: ownerRole)
        } catch {
            throw .unexpected
        }
    }

    static func partnerJoinCheck(on share: any PairedShare, after wait: Duration?) async -> NearbyHandshake.Input {
        if let wait {
            try? await Task.sleep(for: wait)
        }
        do throws(PairingFailure) {
            return .partnerJoinChecked(.success(try await share.hasPartnerJoined()))
        } catch {
            return .partnerJoinChecked(.failure(error))
        }
    }

    func receive(_ input: NearbyHandshake.Input, carrying share: (any PairedShare)? = nil) {
        guard let handshake else { return }
        advance(to: handshake.receiving(input), carrying: share)
    }

    func advance(to next: NearbyHandshake, carrying share: (any PairedShare)? = nil) {
        let previous = phase
        handshake = next
        // 行えなかったことは、並んだことをすべて行ってから知らせる。途中で知らせると、残りを次の段階のあとに行ってしまう。
        let unperformed = next.effects.compactMap { perform($0, carrying: share, after: previous) }
        for input in unperformed {
            receive(input)
        }
    }

    // 行えなかったときは、手順に知らせることを返す。
    func perform(_ effect: NearbyHandshake.Effect, carrying share: (any PairedShare)?, after phase: Phase) -> NearbyHandshake.Input? {
        switch effect {
        case .openChannel:
            openChannel()
        case .reopenChannel:
            closeChannel()
            openChannel()
        case .send(let message):
            return send(message)
        case .prepareShare(let ownerRole):
            prepareShare(ownerRole: ownerRole)
        case .awaitShare:
            return awaitShare()
        case .acceptShare(let url):
            acceptShare(from: url)
        case .keepShare:
            outcome = share
        case .dropShare:
            outcome = nil
        case .checkPartnerJoined:
            return checkPartnerJoined(after: nil)
        case .checkPartnerJoinedAgain:
            return checkPartnerJoined(after: partnerJoinCheckInterval)
        case .record(let failure):
            failures.record(failure, during: "nearby \(phase)")
        case .tearDown:
            tearDown()
        }
        return nil
    }

    func openChannel() {
        let channel = makeChannel()
        self.channel = channel
        let events = channel.events
        eventTask = Task { [weak self] in
            for await event in events {
                self?.receive(.init(event))
            }
        }
        channel.start()
    }

    func send(_ message: NearbyMessage) -> NearbyHandshake.Input? {
        do throws(PairingFailure) {
            try channel?.send(message.text)
            return nil
        } catch {
            return .notSent(message, error)
        }
    }

    func prepareShare(ownerRole: Role) {
        let sharing = sharing
        preparing = Task { () -> Result<(url: URL, share: any PairedShare), PairingFailure> in
            do throws(PairingFailure) {
                return .success(try await sharing.makeShare(initialState: Self.initialState(ownerRole: ownerRole)))
            } catch {
                return .failure(error)
            }
        }
    }

    // 待っているあいだに、切断や取り消しで終わっていたり、選び直されていたりすることがある。
    func awaitShare() -> NearbyHandshake.Input? {
        guard let preparing else { return .made(.failure(.unexpected)) }
        let channel = channel
        shareTask = Task {
            let prepared = await preparing.value
            guard self.channel === channel else { return }
            receive(.made(prepared.map(\.url)), carrying: try? prepared.get().share)
        }
        return nil
    }

    func acceptShare(from url: URL) {
        let channel = channel
        let sharing = sharing
        shareTask = Task {
            let accepted: Result<any PairedShare, PairingFailure>
            do throws(PairingFailure) {
                accepted = .success(try await sharing.acceptShare(from: url))
            } catch {
                accepted = .failure(error)
            }
            guard self.channel === channel else { return }
            receive(.accepted(accepted.map { _ in }), carrying: try? accepted.get())
        }
    }

    func checkPartnerJoined(after wait: Duration?) -> NearbyHandshake.Input? {
        guard let share = outcome else { return .partnerJoinChecked(.failure(.unexpected)) }
        let channel = channel
        Task {
            let checked = await Self.partnerJoinCheck(on: share, after: wait)
            guard self.channel === channel else { return }
            receive(checked)
        }
        return nil
    }

    func tearDown() {
        closeChannel()
        shareTask?.cancel()
        shareTask = nil
        preparing?.cancel()
        preparing = nil
    }

    func closeChannel() {
        eventTask?.cancel()
        eventTask = nil
        channel?.stop()
        channel = nil
    }
}
