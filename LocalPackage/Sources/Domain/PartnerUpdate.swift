//
//  PartnerUpdate.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/29
//

/// サーバーから受け取った状態を、その前に受け取った状態と比べて分かる、相手の操作と、まだ見ていない更新。
public struct PartnerUpdate: Equatable, Sendable {
    public let received: PartnershipState
    /// 知らせる相手の操作。
    public let actions: [PartnerAction]
    public let unseen: UnseenUpdates

    /// - Parameter known: その前にサーバーから受け取った状態。無ければ、相手の操作を知らせない。
    public init(received: PartnershipState, since known: PartnershipState?, adding unseen: UnseenUpdates, to role: Role) {
        let actions = known.map { received.partnerActions(since: $0, for: role) } ?? []
        self.received = received
        self.actions = actions
        self.unseen = unseen.adding(actions).keeping(in: received)
    }
}
