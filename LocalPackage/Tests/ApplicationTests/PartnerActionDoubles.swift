//
//  PartnerActionDoubles.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/31
//

import Application
import Domain
import Foundation

extension PartnerActionAnnouncement {
    static var quiet: Self {
        knowing(nil)
    }

    static func knowing(_ known: PartnershipState?) -> Self {
        .init(knownState: StubKnownState(known: known), unseen: StubUnseen(), notifying: SilentPartnerActions(), message: { _, _ in "" })
    }
}

private struct StubKnownState: KnownStateKeeping {
    let known: PartnershipState?

    func lastKnown() -> PartnershipState? {
        known
    }

    func keep(_ state: PartnershipState) {}

    func forget() {}
}

private struct StubUnseen: UnseenKeeping {
    func lastUnseen() -> UnseenUpdates {
        .init()
    }

    func keep(_ unseen: UnseenUpdates) {}
}

private struct SilentPartnerActions: PartnerActionNotifying {
    func deliver(_ notices: [PartnerActionNotice]) async {}

    func withdrawAll() async {}

    func showBadge(_ count: Int) async {}
}
