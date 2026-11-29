//
//  PartnerActionAnnouncement.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/31
//

import Domain
import Foundation

/// 相手の操作を通知し、まだ見ていない更新を端末に残してアイコンに出す。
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

    @MainActor
    func announce(_ update: PartnerUpdate) async {
        knownState.keep(update.received)
        if !update.actions.isEmpty {
            await notifying.deliver(update.actions.map { PartnerActionNotice(action: $0, message: message($0, update.received)) })
        }
        await record(update.unseen)
    }

    func record(_ unseen: UnseenUpdates) async {
        self.unseen.keep(unseen)
        await notifying.showBadge(unseen.total)
    }

    func clear() async {
        await notifying.withdrawAll()
        knownState.forget()
        unseen.keep(.init())
        await notifying.showBadge(0)
    }
}
