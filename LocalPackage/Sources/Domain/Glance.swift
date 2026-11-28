//
//  Glance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Foundation

/// アプリを開かなくても見られるように出す、相手が待っていること。
public enum Glance: Sendable, Equatable, Codable {
    /// 見届ける人に出す。挑む人が承認を待っている、提出されたビジョンと完了報告の数。
    case awaitingApproval(Int, partner: String?)
    /// 挑む人に出す。`openTasks` は未完了のタスクの数。
    case activeVision(Vision, openTasks: Int)
    /// 挑む人に出す。
    case noActiveVision
}

extension PartnershipState {
    /// ペアを組んでいなければ nil。
    public func glance(for role: Role) -> Glance? {
        guard let pairing else { return nil }
        switch role {
        case .manager:
            let visions = visions.filter { $0.status == .proposed }.count
            let reports = tasks.filter { $0.status == .reported }.count
            return .awaitingApproval(visions + reports, partner: pairing.name(of: .player))
        case .player:
            guard let vision = activeVision else { return .noActiveVision }
            return .activeVision(vision, openTasks: tasks(for: vision.id).filter { $0.status == .todo }.count)
        }
    }
}
