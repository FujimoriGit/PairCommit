//
//  PartnerActionAnnouncement.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/31
//

import Domain
import Foundation

/// 受け取った状態を前に受け取った状態と比べ、相手がその役割に向けて行った操作を通知し、まだ見ていない更新として数える。
public struct PartnerActionAnnouncement: Sendable {
    private let knownState: any KnownStateKeeping
    private let unseen: any UnseenKeeping
    private let notifying: any PartnerActionNotifying
    private let message: @Sendable (PartnerAction, PartnershipState) -> String

    public init(
        knownState: any KnownStateKeeping,
        unseen: any UnseenKeeping,
        notifying: any PartnerActionNotifying,
        message: @escaping @Sendable (PartnerAction, PartnershipState) -> String
    ) {
        self.knownState = knownState
        self.unseen = unseen
        self.notifying = notifying
        self.message = message
    }

    var lastKnown: PartnershipState? {
        knownState.lastKnown()
    }

    var lastUnseen: UnseenUpdates {
        unseen.lastUnseen()
    }

    /// サーバーから受け取った状態だけを渡す。`known` は、その前にサーバーから受け取った状態。
    /// - Returns: 相手の操作を足した、まだ見ていない更新。
    @MainActor
    func announce(
        _ received: PartnershipState,
        since known: PartnershipState?,
        adding current: UnseenUpdates,
        to role: Role
    ) async -> UnseenUpdates {
        knownState.keep(received)
        let actions = known.map { received.partnerActions(since: $0, for: role) } ?? []
        if !actions.isEmpty {
            await notifying.deliver(actions.map { PartnerActionNotice(action: $0, message: message($0, received)) })
        }
        return await record(current.adding(actions).keeping(in: received))
    }

    /// - Returns: 見た対象を外した、まだ見ていない更新。
    @MainActor
    func see(_ subjects: Set<Note.Subject>, in state: PartnershipState, from current: UnseenUpdates) async -> UnseenUpdates {
        await record(current.seeing(subjects).keeping(in: state))
    }

    func clear() async {
        await notifying.withdrawAll()
        knownState.forget()
        unseen.keep(.init())
        await notifying.showBadge(0)
    }
}

// MARK: - Private

private extension PartnerActionAnnouncement {
    func record(_ next: UnseenUpdates) async -> UnseenUpdates {
        unseen.keep(next)
        await notifying.showBadge(next.total)
        return next
    }
}
