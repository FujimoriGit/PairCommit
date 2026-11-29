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
        .init(knownState: StubKnownState(known: nil), unseen: EmptyUnseen(), notifying: SilentPartnerActions(), message: { _, _ in "" })
    }

    static func recording(into notifications: RecordingPartnerActions, known: PartnershipState? = nil) -> Self {
        .init(knownState: StubKnownState(known: known), unseen: EmptyUnseen(), notifying: notifications, message: { _, _ in "操作" })
    }
}

@MainActor
final class RecordingPartnerActions: PartnerActionNotifying {
    private(set) var notices: [PartnerActionNotice] = []
    private(set) var badges: [Int] = []

    func deliver(_ notices: [PartnerActionNotice]) async {
        self.notices += notices
    }

    func withdrawAll() async {}

    func showBadge(_ count: Int) async {
        badges.append(count)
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

private struct EmptyUnseen: UnseenKeeping {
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
