//
//  PartnershipStore.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/07/04
//

import Domain
import Foundation
import Observation

@MainActor
@Observable
public final class PartnershipStore {
    public private(set) var state: PartnershipState
    public let role: Role
    /// `send(_:)` で反映した変更を、保存できずに元へ戻したときの失敗。
    public private(set) var saveFailure: SyncFailure?
    /// 相手が自分に向けて行った操作のうち、まだ開いて見ていないもの。
    public private(set) var unseen: UnseenUpdates

    private let synchronizer: any PartnershipSyncing
    private let failures: any FailureRecording
    private let announcement: PartnerActionAnnouncement
    private var pending: Task<Void, Never>?

    public init(
        role: Role,
        synchronizer: any PartnershipSyncing,
        state: PartnershipState,
        failures: any FailureRecording,
        announcement: PartnerActionAnnouncement
    ) {
        self.role = role
        self.synchronizer = synchronizer
        self.state = state
        self.failures = failures
        self.announcement = announcement
        unseen = announcement.lastUnseen
    }

    /// 共有から同期を始め、ペアでの役割を決める。共有にまだペアが入っていないか、もう終わっていれば nil。
    /// 前に受け取った状態から相手が行った操作は、通知する。
    public convenience init?(
        starting share: any PairedShare,
        failures: any FailureRecording,
        announcement: PartnerActionAnnouncement
    ) async throws(SyncFailure) {
        let synchronizer = share.synchronizer()
        let state: PartnershipState
        do throws(SyncFailure) {
            state = try await synchronizer.start()
        } catch {
            failures.record(error, during: "start")
            throw error
        }
        guard let ownerRole = state.pairing?.ownerRole else { return nil }
        let agreement = PairingAgreement(ownerRole: ownerRole, isOwner: share.isOwner)
        self.init(
            role: agreement.role,
            synchronizer: synchronizer,
            state: state,
            failures: failures,
            announcement: announcement
        )
        await receive(state, since: announcement.lastKnown)
    }

    /// 最新の状態を取り直し、前に受け取った状態から相手が行った操作を通知する。
    public func refresh() async throws(SyncFailure) {
        let failure = await serialized { [self] () -> SyncFailure? in
            do throws(SyncFailure) {
                let loaded = try await synchronizer.load()
                let known = state
                state = loaded
                await receive(loaded, since: known)
                return nil
            } catch {
                return error
            }
        }
        if let failure {
            failures.record(failure, during: "refresh")
            throw failure
        }
    }

    /// 失敗したときは、`file` と `function` を操作した場所として記録する。
    public func perform<Rejection: Error>(
        _ transform: @escaping @Sendable (PartnershipState, Role) throws(Rejection) -> PartnershipState,
        file: String = #fileID,
        function: String = #function
    ) async throws(PartnershipFailure<Rejection>) {
        let failure = await serialized { [self] in
            await apply(transform, to: state, remaining: Self.attempts)
        }
        if let failure {
            failures.record(failure, during: "\(file) \(function)")
            throw failure
        }
    }

    /// `perform(_:)` と同じく保存を待たずに反映するが、失敗は投げずに `saveFailure` に残す。
    /// 反映した画面が保存の前に消える操作に使う。
    /// - Returns: 保存できたかどうか。
    @discardableResult
    public func send<Rejection: Error>(
        _ transform: @escaping @Sendable (PartnershipState, Role) throws(Rejection) -> PartnershipState,
        file: String = #fileID,
        function: String = #function
    ) async -> Bool {
        do throws(PartnershipFailure<Rejection>) {
            try await perform(transform, file: file, function: function)
            return true
        } catch {
            switch error {
            // 押せる状態で押した操作が成り立たないのは、押したあとに相手の変更が届いたとき。
            case .rejected: saveFailure = .outdated(latest: state)
            case .notSynchronized(let failure): saveFailure = failure
            }
            return false
        }
    }

    public func dismissSaveFailure() {
        saveFailure = nil
    }

    /// 開いて見た対象を、まだ見ていない更新から外す。
    public func see(_ subjects: Set<Note.Subject>) async {
        guard subjects.contains(where: { unseen.count(on: $0) > 0 }) else { return }
        unseen = unseen.seeing(subjects, in: state)
        await announcement.leave(unseen)
    }
}

// MARK: - Private

private extension PartnershipStore {
    static let attempts = 3

    func apply<Rejection: Error>(
        _ transform: @Sendable (PartnershipState, Role) throws(Rejection) -> PartnershipState,
        to base: PartnershipState,
        remaining: Int
    ) async -> PartnershipFailure<Rejection>? {
        let next: PartnershipState
        do throws(Rejection) {
            next = try transform(base, role)
        } catch {
            state = base
            return .rejected(error)
        }
        state = next
        let failure: SyncFailure?
        do throws(SyncFailure) {
            try await synchronizer.save(next, replacing: base)
            failure = nil
        } catch {
            failure = error
        }
        switch Settlement(failure: failure, attempts: remaining) {
        case .saved:
            await receive(next, since: base)
            return nil
        case .retrying(let latest):
            await receive(latest, since: base)
            return await apply(transform, to: latest, remaining: remaining - 1)
        case .outdated(let latest):
            state = latest
            await receive(latest, since: base)
            return .notSynchronized(.outdated(latest: latest))
        case .unavailable:
            state = base
            return .notSynchronized(.unavailable)
        }
    }

    func receive(_ received: PartnershipState, since known: PartnershipState?) async {
        let actions = received.partnerActions(since: known, for: role)
        unseen = unseen.adding(actions, in: received)
        await announcement.announce(actions, in: received)
        // 通知を届けている間に、開いて見た対象が外れていることがある。
        await announcement.leave(unseen)
    }

    // 保存と取り直しを1件ずつ流す。重ねると、サーバーに着く順とローカルの順が食い違う。
    func serialized<T: Sendable>(_ body: @escaping @MainActor () async -> T) async -> T {
        let queued = pending
        let turn = Task { @MainActor in
            await queued?.value
            return await body()
        }
        pending = Task { _ = await turn.value }
        return await turn.value
    }
}
