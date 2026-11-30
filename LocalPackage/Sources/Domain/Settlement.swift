//
//  Settlement.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

/// 自分の操作を保存した結果から決まる、次にすること。
public enum Settlement: Equatable, Sendable {
    case saved
    /// 相手の操作が先に保存されていた。相手の状態に、自分の操作をかけ直す。
    case retrying(over: PartnershipState)
    /// 相手の操作が先に保存されていて、かけ直せる回数が残っていない。手元の状態は相手の状態になる。
    case outdated(PartnershipState)
    /// 保存できなかった。手元の状態は、操作の前に戻る。
    case unavailable

    /// - Parameters:
    ///   - failure: 保存できたときは nil。
    ///   - attempts: この保存を含めて、保存を試せる残りの回数。
    public init(failure: SyncFailure?, attempts: Int) {
        switch failure {
        case nil: self = .saved
        case .outdated(let latest): self = attempts > 1 ? .retrying(over: latest) : .outdated(latest)
        case .unavailable: self = .unavailable
        }
    }
}
