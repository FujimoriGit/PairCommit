//
//  StubShare.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/03
//

import Domain

struct StubShare: PairedShare {
    let isOwner: Bool
    let stored: any PartnershipSyncing

    init(isOwner: Bool, synchronizer: any PartnershipSyncing = InMemorySynchronizer()) {
        self.isOwner = isOwner
        stored = synchronizer
    }

    func synchronizer() -> any PartnershipSyncing {
        stored
    }

    func save() {}

    func hasPartnerJoined() async throws(PairingFailure) -> Bool {
        true
    }

    func end() async throws(PairingFailure) {}

    func endOtherPairs() async throws(PairingFailure) {}
}
