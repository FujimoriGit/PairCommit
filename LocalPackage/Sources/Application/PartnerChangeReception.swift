//
//  PartnerChangeReception.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/10
//

import Domain
import Foundation

/// 相手の変更を知らせるプッシュを受けたときに、状態を取り直して通知する。
public struct PartnerChangeReception: Sendable {
    private let nudges: any NudgeNotifying
    private let glances: any GlanceKeeping
    private let nudgeMessage: @Sendable (Nudge, PartnershipState) -> String

    public init(
        nudges: any NudgeNotifying,
        glances: any GlanceKeeping,
        nudgeMessage: @escaping @Sendable (Nudge, PartnershipState) -> String
    ) {
        self.nudges = nudges
        self.glances = glances
        self.nudgeMessage = nudgeMessage
    }

    /// 状態を取り直し、相手がこの端末の役割に向けて行った操作を通知する。前面にいなければ、催促も通知し、相手が待っていることの表示も揃える。
    /// まだペアにつないでいなければ、つないでから取り直す。前面にいれば、つなぐときに通知の許可を求める。
    /// ペアを組んでいなければ何もせず false を返す。
    @MainActor
    public func receive(in session: PartnershipSession, isActive: Bool) async throws(SyncFailure) -> Bool {
        guard let store = try await session.connectedStore(requestingPermission: isActive) else { return false }
        try await store.refresh()
        guard !isActive else { return true }
        let state = store.state
        glances.keep(state.glance(for: store.role))
        await nudges.post(for: store.role, in: state) { nudgeMessage($0, state) }
        return true
    }
}
