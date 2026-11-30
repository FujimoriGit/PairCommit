//
//  PartnershipSession.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/12
//

import Domain
import Foundation
import Observation

/// 起動してから、相手とペアを組み、そのペアを使い終えるまで。
@MainActor
@Observable
public final class PartnershipSession {
    public enum Stage {
        case choosingRole(Interruption?)
        case pairingNearby
        case pairingRemotely
        case connecting(SyncFailure?)
        case paired(PartnershipStore)
    }

    public typealias Interruption = PairingInterruption

    public enum LinkRefusal: Error, Equatable {
        case alreadyPaired
        case pairingInProgress
    }

    public let nearby: NearbyPairing
    public let remote: RemotePairing
    /// 役割を選び、ペアの組み方を選んでいる途中の役割。
    public var chosenRole: Role?
    /// 利用者が押した通知の対象。ペアの画面が受け取るまで持っておく。
    public private(set) var requestedSubject: NotificationSubject?

    private let sharing: any PartnershipSharing
    private let nudges: any NudgeNotifying
    private let glances: any GlanceKeeping
    private let announcement: PartnerActionAnnouncement
    private let failures: any FailureRecording
    private let nudgeMessage: @Sendable (Nudge, PartnershipState) -> String
    private var connection: Connection
    private var keptGlance = KeptGlance.unknown

    public init(
        sharing: any PartnershipSharing,
        inviting: any PartnershipInviting,
        nudges: any NudgeNotifying,
        glances: any GlanceKeeping,
        announcement: PartnerActionAnnouncement,
        failures: any FailureRecording,
        nudgeMessage: @escaping @Sendable (Nudge, PartnershipState) -> String,
        makeNearbyChannel: @escaping @MainActor () -> any NearbyChannel
    ) {
        self.sharing = sharing
        self.nudges = nudges
        self.glances = glances
        self.announcement = announcement
        self.failures = failures
        self.nudgeMessage = nudgeMessage
        nearby = NearbyPairing(sharing: sharing, failures: failures, makeChannel: makeNearbyChannel)
        remote = RemotePairing(inviting: inviting, failures: failures)
        connection = sharing.savedShare().map { .connecting($0, origin: .resumed, failure: nil) } ?? .unpaired(nil)
    }

    public var stage: Stage {
        switch connection {
        case .paired(_, let store): .paired(store)
        // ペアができてからつながるまでは、ペアリングの画面のまま待つ。
        case _ where nearby.phase != .idle: .pairingNearby
        case .connecting(_, _, let failure): .connecting(failure)
        case .starting: .connecting(nil)
        case .unpaired where remote.phase != .idle: .pairingRemotely
        case .unpaired(let interruption): .choosingRole(interruption)
        }
    }

    public var store: PartnershipStore? {
        guard case .paired(_, let store) = connection else { return nil }
        return store
    }

    /// 使っているペアのストア。つないでいる途中ならつなぎ終わるのを待ち、まだつないでいなければつなぐ。
    /// ペアを組んでいなければ nil。
    func connectedStore(requestingPermission: Bool) async throws(SyncFailure) -> PartnershipStore? {
        switch connection {
        case .unpaired: return nil
        case .paired(_, let store): return store
        case .starting(_, _, let starting): await starting.value
        case .connecting(let share, let origin, _):
            await connect(to: share, origin: origin, requestingPermission: requestingPermission)
        }
        switch connection {
        case .paired(_, let store): return store
        case .connecting(_, _, .some(let failure)): throw failure
        case .unpaired, .connecting, .starting: return nil
        }
    }

    /// 端末に前のペアが残っていなければ、端末の外に残っているペアを探し、見つかればつなぐ段階に入る。
    /// 組み方を選んでいる途中や、探している間に組み始めたときは、見つかっても引き戻さない。
    public func resumeRemainingPairing() async {
        guard isChoosingRole else { return }
        let found: (any PairedShare)?
        do throws(PairingFailure) {
            found = try await sharing.remainingShare()
        } catch {
            failures.record(error, during: "resumeRemainingPairing")
            return
        }
        guard let remaining = found, isChoosingRole else { return }
        remaining.save()
        connection = .connecting(remaining, origin: .resumed, failure: nil)
    }

    /// つなぐ段階に入ったペアにつなぐ。つなげずに失敗しているときは何もしない。
    public func connect() async {
        guard case .connecting(let share, let origin, nil) = connection else { return }
        await connect(to: share, origin: origin)
    }

    public func retryConnecting() async {
        guard case .connecting(let share, let origin, .some(_)) = connection else { return }
        await connect(to: share, origin: origin)
    }

    /// 前のペアへのつなぎ直しをやめ、役割の選択に戻る。
    public func startOver() async {
        sharing.declineRemainingShare()
        await returnToRolePicker(with: nil)
    }

    public func pairNearby(as role: Role) {
        leaveRolePicker()
        nearby.start(as: role)
    }

    public func finishNearbyPairing() async {
        guard nearby.phase == .done else { return }
        guard let share = nearby.outcome else {
            await returnToRolePicker(with: .pairingResultMissing)
            return
        }
        share.save()
        await connect(to: share, origin: .newlyPaired)
    }

    public func invite(ownerRole: Role) {
        leaveRolePicker()
        remote.invite(ownerRole: ownerRole)
    }

    public func accept(_ link: URL) throws(LinkRefusal) {
        let refusal: LinkRefusal
        switch connection {
        case .connecting, .starting, .paired:
            refusal = .alreadyPaired
        case .unpaired where remote.phase != .idle || nearby.phase != .idle:
            refusal = .pairingInProgress
        case .unpaired:
            leaveRolePicker()
            remote.receive(link)
            return
        }
        failures.record(refusal, during: "accept")
        throw refusal
    }

    public func pairRemotely() async {
        guard remote.failure == nil else { return }
        guard let share = await remote.run() else {
            if remote.phase == .idle {
                await returnToRolePicker(with: nil)
            }
            return
        }
        share.save()
        connection = .connecting(share, origin: .newlyPaired, failure: nil)
        remote.reset()
    }

    public func cancelRemotePairing() async {
        await remote.cancel()
        guard remote.phase == .idle else { return }
        await returnToRolePicker(with: nil)
    }

    /// ペアの状態が変わったら呼ぶ。ペアが終わっていれば役割の選択に戻り、続いていれば催促の通知と、相手が待っていることの表示を揃える。
    public func followStateChange() async {
        guard case .paired(_, let store) = connection else { return }
        let state = store.state
        guard state.pairing != nil else {
            await returnToRolePicker(with: .partnershipEnded)
            return
        }
        keepGlance(state.glance(for: store.role))
        let message = nudgeMessage
        await nudges.post(for: store.role, in: state) { message($0, state) }
    }

    /// 押された通知の対象を、ペアの画面が受け取るまで持っておく。
    public func open(_ subject: NotificationSubject) {
        requestedSubject = subject
    }

    /// 押された通知の対象を受け取る。受け取った対象はもう持たない。
    public func takeRequestedSubject() -> NotificationSubject? {
        defer { requestedSubject = nil }
        return requestedSubject
    }

    /// 相手の側でもペアを終わらせ、役割の選択に戻る。前に組んで残っているペアも終わらせる。
    public func endPartnership() async throws(PairingFailure) {
        guard case .paired(let share, _) = connection else { return }
        do throws(PairingFailure) {
            // いまのペアを先に終わらせると、残りで失敗したときに、終わったペアを出したまま止まる。
            try await share.endOtherPairs()
            try await share.end()
        } catch {
            failures.record(error, during: "endPartnership")
            throw error
        }
        await returnToRolePicker(with: nil)
    }
}

extension PartnershipSession.Stage: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case let (.choosingRole(lhs), .choosingRole(rhs)): lhs == rhs
        case (.pairingNearby, .pairingNearby), (.pairingRemotely, .pairingRemotely): true
        case let (.connecting(lhs), .connecting(rhs)): lhs == rhs
        case let (.paired(lhs), .paired(rhs)): lhs === rhs
        case (.choosingRole, _), (.pairingNearby, _), (.pairingRemotely, _), (.connecting, _), (.paired, _): false
        }
    }
}

// MARK: - Private

private extension PartnershipSession {
    enum Connection {
        case unpaired(Interruption?)
        case connecting(any PairedShare, origin: PairOrigin, failure: SyncFailure?)
        case starting(any PairedShare, origin: PairOrigin, Task<Void, Never>)
        case paired(any PairedShare, PartnershipStore)
    }

    var isChoosingRole: Bool {
        guard case .unpaired = connection else { return false }
        return nearby.phase == .idle && remote.phase == .idle && chosenRole == nil
    }

    func leaveRolePicker() {
        connection = .unpaired(nil)
        chosenRole = nil
    }

    func connect(to share: any PairedShare, origin: PairOrigin, requestingPermission: Bool = true) async {
        let starting = Task { await start(share, origin: origin, requestingPermission: requestingPermission) }
        connection = .starting(share, origin: origin, starting)
        await starting.value
    }

    func start(_ share: any PairedShare, origin: PairOrigin, requestingPermission: Bool) async {
        let started: PartnershipStore?
        do throws(SyncFailure) {
            started = try await PartnershipStore(starting: share, failures: failures, announcement: announcement)
        } catch {
            connection = .connecting(share, origin: origin, failure: error)
            nearby.reset()
            return
        }
        guard let started else {
            await returnToRolePicker(with: origin.interruptionWithoutPair)
            return
        }
        await use(started, on: share, origin: origin, requestingPermission: requestingPermission)
    }

    func use(_ store: PartnershipStore, on share: any PairedShare, origin: PairOrigin, requestingPermission: Bool) async {
        if requestingPermission {
            await nudges.requestPermission()
        }
        connection = .paired(share, store)
        guard origin.endsOtherPairs else { return }
        do throws(PairingFailure) {
            try await share.endOtherPairs()
        } catch {
            failures.record(error, during: "endOtherPairs")
        }
    }

    func keepGlance(_ glance: Glance?) {
        guard let kept = keptGlance.keeping(glance) else { return }
        keptGlance = kept
        glances.keep(glance)
    }

    func returnToRolePicker(with interruption: Interruption?) async {
        if let interruption {
            failures.record(interruption, during: "returnToRolePicker")
        }
        await nudges.withdrawAll()
        keepGlance(nil)
        await announcement.clear()
        sharing.clearSavedShare()
        remote.reset()
        connection = .unpaired(interruption)
        nearby.reset()
    }
}
