//
//  PartnerActionAnnouncement.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/31
//

import Domain
import Foundation

/// 相手がその役割に向けて行った操作を通知し、まだ見ていない更新とアプリのアイコンの数字を端末に残す。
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

    /// サーバーから受け取った状態だけを渡す。
    @MainActor
    func announce(_ actions: [PartnerAction], in received: PartnershipState, leaving next: UnseenUpdates) async {
        knownState.keep(received)
        unseen.keep(next)
        if !actions.isEmpty {
            await notifying.deliver(actions.map { PartnerActionNotice(action: $0, message: message($0, received)) })
        }
        await notifying.showBadge(next.total)
    }

    @MainActor
    func leave(_ next: UnseenUpdates) async {
        unseen.keep(next)
        await notifying.showBadge(next.total)
    }

    func clear() async {
        await notifying.withdrawAll()
        knownState.forget()
        unseen.keep(.init())
        await notifying.showBadge(0)
    }
}
