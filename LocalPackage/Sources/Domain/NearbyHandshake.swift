//
//  NearbyHandshake.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

import Foundation

/// 近くにいる相手と、ペアの入った共有を受け渡す手順。
/// 届いたものごとに次の段階を決め、端末の外に頼むことを `effects` に並べる。
public struct NearbyHandshake: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case searching
        case connected
        case sharing
        case handedOver
        case done
        case failed(Failure)
    }

    public enum Failure: Error, Equatable, Sendable {
        case sameRole(Role)
        case partnerFailed
        case external(PairingFailure)
    }

    public enum Input: Sendable {
        case connected
        case received(String)
        case disconnected
        case unavailable
        case notPermitted
        case made(Result<URL, PairingFailure>)
        case accepted(Result<Void, PairingFailure>)
        case partnerJoinChecked(Result<Bool, PairingFailure>)
        case notSent(NearbyMessage, PairingFailure)
    }

    public enum Effect: Equatable, Sendable {
        case openChannel
        case reopenChannel
        /// 送れなかったときは、`Input.notSent` で知らせる。
        case send(NearbyMessage)
        /// 共有を作り始める。結果は `awaitShare` で待つ。
        case prepareShare(ownerRole: Role)
        case awaitShare
        case acceptShare(URL)
        /// 作った共有か、参加した共有を、ペアリングの結果として持つ。
        case keepShare
        case dropShare
        case checkPartnerJoined
        /// 間をおいてから、相手が参加したかをもう一度確かめる。
        case checkPartnerJoinedAgain
        case record(Failure)
        case tearDown
    }

    public let role: Role
    public let phase: Phase
    /// この段階に入るときに、端末の外に頼むこと。並んだ順に行う。
    public let effects: [Effect]
    private let pending: Pending?
    private let preparesEarly: Bool

    /// 相手を探し始める。
    public init(role: Role) {
        // 見届ける人は共有を作る側なので、相手とつながるのを待たずに作り始める。
        let preparesEarly = role == .manager
        self.init(
            role: role,
            phase: .searching,
            pending: nil,
            preparesEarly: preparesEarly,
            effects: (preparesEarly ? [.prepareShare(ownerRole: role)] : []) + [.openChannel]
        )
    }

    public func receiving(_ input: Input) -> Self {
        switch input {
        case .connected:
            moving(to: phase == .searching ? .connected : phase, pending: pending, [.send(.role(role))])
        case .received(let text):
            NearbyMessage(text).map(responding(to:)) ?? ignoring
        case .disconnected:
            disconnecting
        case .unavailable:
            moving(to: .failed(.external(.nearbyUnavailable)), [.record(.external(.nearbyUnavailable)), .tearDown])
        case .notPermitted:
            notPermitted
        case .made(let made):
            madeShare(made)
        case .accepted(let accepted):
            acceptedShare(accepted)
        case .partnerJoinChecked(let checked):
            checkedPartnerJoined(checked)
        case .notSent(let message, let failure):
            notSent(message, failure)
        }
    }
}

public extension NearbyHandshake.Input {
    init(_ event: NearbyEvent) {
        switch event {
        case .connected: self = .connected
        case .received(let text): self = .received(text)
        case .disconnected: self = .disconnected
        case .failed: self = .unavailable
        case .notPermitted: self = .notPermitted
        }
    }
}

// MARK: - Private

private extension NearbyHandshake {
    enum Pending: Equatable, Sendable {
        case making(ownerRole: Role, handsOverOnRefusal: Bool, preparedEarly: Bool)
        case accepting
        case awaitingAcknowledgement
        case checkingPartnerJoined(checks: Int)
    }

    static let partnerJoinChecks = 5

    init(role: Role, phase: Phase, pending: Pending?, preparesEarly: Bool, effects: [Effect]) {
        self.role = role
        self.phase = phase
        self.pending = pending
        self.preparesEarly = preparesEarly
        self.effects = effects
    }

    var ignoring: Self {
        moving(to: phase, pending: pending)
    }

    var disconnecting: Self {
        switch phase {
        case .connected, .handedOver:
            moving(to: .failed(.external(.disconnected)), [.record(.external(.disconnected)), .tearDown])
        case .sharing:
            disconnectedWhileSharing
        // 完了後や、失敗を知らせたあとの切断は正常。
        case .done, .failed:
            moving(to: phase, [.tearDown])
        // 見つけた相手とつなぐのに失敗している。開き直さないと、同じ相手を二度目は見つけない。
        case .searching:
            moving(to: .searching, [.reopenChannel])
        case .idle:
            ignoring
        }
    }

    // 共有を作っている途中と参加している途中は、その結果で決まる。
    var disconnectedWhileSharing: Self {
        let record = Effect.record(.external(.disconnected))
        switch pending {
        case .awaitingAcknowledgement:
            return moving(to: .sharing, pending: .checkingPartnerJoined(checks: 0), [record, .checkPartnerJoined])
        case .making, .accepting, .checkingPartnerJoined, nil:
            return moving(to: .sharing, pending: pending, [record])
        }
    }

    var notPermitted: Self {
        switch phase {
        case .idle, .searching, .connected, .sharing, .handedOver: failing(with: .nearbyNotPermitted)
        case .done, .failed: ignoring
        }
    }

    func responding(to message: NearbyMessage) -> Self {
        switch message {
        case .role(let partnerRole): meeting(partnerRole)
        case .failure: partnerFailing
        case .acknowledgement: acknowledged
        case .handOver(let partnerRole): takingOver(from: partnerRole)
        case .share(let url): accepting(url)
        }
    }

    func meeting(_ partnerRole: Role) -> Self {
        // 接続の知らせと受信のどちらが先に届くかは、文書で約束されていない。
        guard phase == .searching || phase == .connected else { return ignoring }
        // 止めるときは、相手も同じ判定で止まるので知らせない。すぐ切ると、こちらの送信が届く前にセッションが落ちることがある。
        guard partnerRole != role else { return moving(to: .failed(.sameRole(role)), [.record(.sameRole(role))]) }
        guard role == .manager else { return moving(to: .connected) }
        return making(ownerRole: role, handsOverOnRefusal: true)
    }

    func takingOver(from partnerRole: Role) -> Self {
        guard phase == .connected else { return ignoring }
        return making(ownerRole: partnerRole.counterpart, handsOverOnRefusal: false)
    }

    func making(ownerRole: Role, handsOverOnRefusal: Bool) -> Self {
        moving(
            to: .sharing,
            pending: .making(ownerRole: ownerRole, handsOverOnRefusal: handsOverOnRefusal, preparedEarly: preparesEarly),
            preparesEarly ? [.awaitShare] : [.prepareShare(ownerRole: ownerRole), .awaitShare]
        )
    }

    var partnerFailing: Self {
        switch phase {
        case .connected, .sharing:
            moving(to: .failed(.partnerFailed), [.dropShare, .record(.partnerFailed), .tearDown])
        case .handedOver:
            moving(to: .failed(.external(.storageFull)), [.dropShare, .record(.external(.storageFull)), .tearDown])
        case .idle, .searching, .done, .failed:
            ignoring
        }
    }

    var acknowledged: Self {
        switch pending {
        case .awaitingAcknowledgement, .checkingPartnerJoined: moving(to: .done, [.tearDown])
        case .making, .accepting, nil: ignoring
        }
    }

    func accepting(_ url: URL) -> Self {
        switch phase {
        case .connected, .handedOver: moving(to: .sharing, pending: .accepting, [.acceptShare(url)])
        case .idle, .searching, .sharing, .done, .failed: ignoring
        }
    }

    func madeShare(_ made: Result<URL, PairingFailure>) -> Self {
        guard case .making(let ownerRole, let handsOverOnRefusal, let preparedEarly) = pending else { return ignoring }
        let failure: PairingFailure
        switch made {
        case .success(let url):
            return moving(to: .sharing, pending: .awaitingAcknowledgement, [.keepShare, .send(.share(url))])
        case .failure(let refusal):
            failure = refusal
        }
        if preparedEarly, failure != .storageFull {
            // 探し始めたときには通らなかった通信が、いまは通ることがある。
            return moving(
                to: .sharing,
                pending: .making(ownerRole: ownerRole, handsOverOnRefusal: handsOverOnRefusal, preparedEarly: false),
                [.record(.external(failure)), .prepareShare(ownerRole: ownerRole), .awaitShare]
            )
        }
        // 保存先に空きがあっても、自分の使用量が無料の容量を超えていると断られる（FB16214848）。
        guard failure == .storageFull, handsOverOnRefusal else { return failing(with: failure) }
        return moving(to: .handedOver, [.send(.handOver(ownerRole))])
    }

    func acceptedShare(_ accepted: Result<Void, PairingFailure>) -> Self {
        guard pending == .accepting else { return ignoring }
        switch accepted {
        // すぐ切断すると ACK が届く前にセッションが落ちることがある。切るのは相手が受け取って切断したとき。
        case .success: return moving(to: .done, [.keepShare, .send(.acknowledgement)])
        case .failure(let failure): return failing(with: failure)
        }
    }

    func checkedPartnerJoined(_ checked: Result<Bool, PairingFailure>) -> Self {
        guard case .checkingPartnerJoined(let checks) = pending else { return ignoring }
        let failure: PairingFailure
        switch checked {
        case .success(true): return moving(to: .done, [.tearDown])
        case .success(false): failure = .disconnected
        case .failure(let unknown): failure = unknown
        }
        guard checks + 1 < Self.partnerJoinChecks else {
            return moving(to: .failed(.external(failure)), [.dropShare, .record(.external(failure)), .tearDown])
        }
        return moving(to: .sharing, pending: .checkingPartnerJoined(checks: checks + 1), [.checkPartnerJoinedAgain])
    }

    func notSent(_ message: NearbyMessage, _ failure: PairingFailure) -> Self {
        switch message {
        case .acknowledgement, .failure: moving(to: phase, pending: pending, [.tearDown])
        case .role, .handOver, .share: failing(with: failure)
        }
    }

    // 知らせないと、相手には接続が切れたとしか見えない。すぐ切ると届く前にセッションが落ちるので、
    // 切るのは相手が受け取って切断したとき。
    func failing(with failure: PairingFailure) -> Self {
        moving(to: .failed(.external(failure)), [.dropShare, .record(.external(failure)), .send(.failure)])
    }

    func moving(to phase: Phase, pending: Pending? = nil, _ effects: [Effect] = []) -> Self {
        .init(role: role, phase: phase, pending: pending, preparesEarly: preparesEarly, effects: effects)
    }
}
