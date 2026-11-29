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
        advance(to: NearbyHandshake(role: role))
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

    /// - Parameter share: `input` が知らせる、作り終えた共有か参加した共有。
    func receive(_ input: NearbyHandshake.Input, carrying share: (any PairedShare)? = nil) {
        guard let handshake else { return }
        advance(to: handshake.receiving(input), carrying: share)
    }

    func advance(to next: NearbyHandshake, carrying share: (any PairedShare)? = nil) {
        let previous = phase
        handshake = next
        for effect in next.effects {
            perform(effect, carrying: share, after: previous)
        }
    }

    func perform(_ effect: NearbyHandshake.Effect, carrying share: (any PairedShare)?, after phase: Phase) {
        switch effect {
        case .openChannel:
            openChannel()
        case .reopenChannel:
            closeChannel()
            openChannel()
        case .send(let message):
            send(message)
        case .prepareShare(let ownerRole):
            prepareShare(ownerRole: ownerRole)
        case .awaitShare:
            awaitShare()
        case .acceptShare(let url):
            acceptShare(from: url)
        case .keepShare:
            outcome = share
        case .dropShare:
            outcome = nil
        case .checkPartnerJoined:
            checkPartnerJoined(after: nil)
        case .checkPartnerJoinedAgain:
            checkPartnerJoined(after: partnerJoinCheckInterval)
        case .record(let failure):
            failures.record(failure, during: "nearby \(phase)")
        case .tearDown:
            tearDown()
        }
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

    func send(_ message: NearbyMessage) {
        do throws(PairingFailure) {
            try channel?.send(message.text)
        } catch {
            receive(.notSent(message, error))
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
    func awaitShare() {
        guard let preparing else { return }
        let channel = channel
        shareTask = Task {
            let prepared = await preparing.value
            guard self.channel === channel else { return }
            receive(.made(prepared.map(\.url)), carrying: try? prepared.get().share)
        }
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

    func checkPartnerJoined(after wait: Duration?) {
        guard let share = outcome else { return }
        let channel = channel
        Task {
            let checked = await Self.partnerJoinCheck(on: share, after: wait)
            guard self.channel === channel else { return }
            receive(checked)
        }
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
