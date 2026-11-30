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
        /// 作り始めた共有が無いときは、作れなかったとして `Input.made` で知らせる。
        case awaitShare
        case acceptShare(URL)
        /// 作った共有か、参加した共有を、ペアリングの結果として持つ。
        case keepShare
        case dropShare
        /// 結果として持つ共有が無いときは、確かめられなかったとして `Input.partnerJoinChecked` で知らせる。
        case checkPartnerJoined
        /// 間をおいてから、相手が参加したかをもう一度確かめる。
        case checkPartnerJoinedAgain
        case record(Failure)
        case tearDown
    }

    public let role: Role
    /// この段階に入るときに、端末の外に頼むこと。並んだ順に行う。
    public let effects: [Effect]
    private let stage: Stage

    /// 相手を探し始める。
    public init(role: Role) {
        let searching = Self(role: role, stage: .searching, effects: [])
        self = searching.moving(
            to: .searching,
            searching.preparesEarly ? [.prepareShare(ownerRole: role), .openChannel] : [.openChannel]
        )
    }

    public var phase: Phase {
        switch stage {
        case .searching: .searching
        case .connected: .connected
        case .sharing: .sharing
        case .handedOver: .handedOver
        case .done: .done
        case .failed(let failure): .failed(failure)
        }
    }

    public func receiving(_ input: Input) -> Self {
        switch input {
        case .connected:
            moving(to: stage == .searching ? .connected : stage, [.send(.role(role))])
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
    enum Stage: Equatable, Sendable {
        case searching
        case connected
        case sharing(Sharing)
        case handedOver
        case done
        case failed(Failure)
    }

    enum Sharing: Equatable, Sendable {
        case making(ownerRole: Role, handsOverOnRefusal: Bool, preparedEarly: Bool)
        case accepting
        case awaitingAcknowledgement
        case checkingPartnerJoined(checks: Int)
    }

    static let partnerJoinChecks = 5

    init(role: Role, stage: Stage, effects: [Effect]) {
        self.role = role
        self.stage = stage
        self.effects = effects
    }

    // 見届ける人は共有を作る側なので、相手とつながるのを待たずに作り始める。
    var preparesEarly: Bool {
        role == .manager
    }

    var ignoring: Self {
        moving(to: stage)
    }

    var disconnecting: Self {
        switch stage {
        case .connected, .handedOver:
            moving(to: .failed(.external(.disconnected)), [.record(.external(.disconnected)), .tearDown])
        case .sharing(let sharing):
            disconnected(while: sharing)
        // 完了後や、失敗を知らせたあとの切断は正常。
        case .done, .failed:
            moving(to: stage, [.tearDown])
        // 見つけた相手とつなぐのに失敗している。開き直さないと、同じ相手を二度目は見つけない。
        case .searching:
            moving(to: .searching, [.reopenChannel])
        }
    }

    var notPermitted: Self {
        switch stage {
        case .searching, .connected, .sharing, .handedOver: failing(with: .nearbyNotPermitted)
        case .done, .failed: ignoring
        }
    }

    var partnerFailing: Self {
        switch stage {
        case .connected, .sharing:
            moving(to: .failed(.partnerFailed), [.dropShare, .record(.partnerFailed), .tearDown])
        case .handedOver:
            moving(to: .failed(.external(.storageFull)), [.dropShare, .record(.external(.storageFull)), .tearDown])
        case .searching, .done, .failed:
            ignoring
        }
    }

    var acknowledged: Self {
        switch stage {
        case .sharing(.awaitingAcknowledgement), .sharing(.checkingPartnerJoined):
            moving(to: .done, [.tearDown])
        case .searching, .connected, .sharing, .handedOver, .done, .failed:
            ignoring
        }
    }

    // 共有を作っている途中と参加している途中は、その結果で決まる。
    func disconnected(while sharing: Sharing) -> Self {
        let record = Effect.record(.external(.disconnected))
        switch sharing {
        case .awaitingAcknowledgement:
            return moving(to: .sharing(.checkingPartnerJoined(checks: 0)), [record, .checkPartnerJoined])
        case .making, .accepting, .checkingPartnerJoined:
            return moving(to: stage, [record])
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
        guard stage == .searching || stage == .connected else { return ignoring }
        // 止めるときは、相手も同じ判定で止まるので知らせない。すぐ切ると、こちらの送信が届く前にセッションが落ちることがある。
        guard partnerRole != role else { return moving(to: .failed(.sameRole(role)), [.record(.sameRole(role))]) }
        guard role == .manager else { return moving(to: .connected) }
        return making(ownerRole: role, handsOverOnRefusal: true)
    }

    func takingOver(from partnerRole: Role) -> Self {
        guard stage == .connected else { return ignoring }
        return making(ownerRole: partnerRole.counterpart, handsOverOnRefusal: false)
    }

    func making(ownerRole: Role, handsOverOnRefusal: Bool) -> Self {
        moving(
            to: .sharing(.making(ownerRole: ownerRole, handsOverOnRefusal: handsOverOnRefusal, preparedEarly: preparesEarly)),
            preparesEarly ? [.awaitShare] : [.prepareShare(ownerRole: ownerRole), .awaitShare]
        )
    }

    func accepting(_ url: URL) -> Self {
        switch stage {
        case .connected, .handedOver: moving(to: .sharing(.accepting), [.acceptShare(url)])
        case .searching, .sharing, .done, .failed: ignoring
        }
    }

    func madeShare(_ made: Result<URL, PairingFailure>) -> Self {
        guard case .sharing(.making(let ownerRole, let handsOverOnRefusal, let preparedEarly)) = stage else { return ignoring }
        switch made {
        case .success(let url):
            return moving(to: .sharing(.awaitingAcknowledgement), [.keepShare, .send(.share(url))])
        case .failure(let failure) where preparedEarly && failure != .storageFull:
            // 探し始めたときには通らなかった通信が、いまは通ることがある。
            return moving(
                to: .sharing(.making(ownerRole: ownerRole, handsOverOnRefusal: handsOverOnRefusal, preparedEarly: false)),
                [.record(.external(failure)), .prepareShare(ownerRole: ownerRole), .awaitShare]
            )
        // 保存先に空きがあっても、自分の使用量が無料の容量を超えていると断られる（FB16214848）。
        case .failure(.storageFull) where handsOverOnRefusal:
            return moving(to: .handedOver, [.send(.handOver(ownerRole))])
        case .failure(let failure):
            return failing(with: failure)
        }
    }

    func acceptedShare(_ accepted: Result<Void, PairingFailure>) -> Self {
        guard stage == .sharing(.accepting) else { return ignoring }
        switch accepted {
        // すぐ切断すると ACK が届く前にセッションが落ちることがある。切るのは相手が受け取って切断したとき。
        case .success: return moving(to: .done, [.keepShare, .send(.acknowledgement)])
        case .failure(let failure): return failing(with: failure)
        }
    }

    func checkedPartnerJoined(_ checked: Result<Bool, PairingFailure>) -> Self {
        guard case .sharing(.checkingPartnerJoined(let checks)) = stage else { return ignoring }
        let failure: PairingFailure
        switch checked {
        case .success(true): return moving(to: .done, [.tearDown])
        case .success(false): failure = .disconnected
        case .failure(let unknown): failure = unknown
        }
        guard checks + 1 < Self.partnerJoinChecks else {
            return moving(to: .failed(.external(failure)), [.dropShare, .record(.external(failure)), .tearDown])
        }
        return moving(to: .sharing(.checkingPartnerJoined(checks: checks + 1)), [.checkPartnerJoinedAgain])
    }

    func notSent(_ message: NearbyMessage, _ failure: PairingFailure) -> Self {
        switch message {
        case .acknowledgement, .failure: moving(to: stage, [.tearDown])
        case .role, .handOver, .share: failing(with: failure)
        }
    }

    // 知らせないと、相手には接続が切れたとしか見えない。すぐ切ると届く前にセッションが落ちるので、
    // 切るのは相手が受け取って切断したとき。
    func failing(with failure: PairingFailure) -> Self {
        moving(to: .failed(.external(failure)), [.dropShare, .record(.external(failure)), .send(.failure)])
    }

    func moving(to stage: Stage, _ effects: [Effect] = []) -> Self {
        .init(role: role, stage: stage, effects: effects)
    }
}
