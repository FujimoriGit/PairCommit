//
//  Settlement.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/29
//

/// 自分の操作を保存した結果から決まる、手元の状態と、相手の操作の知らせ。
public enum Settlement: Equatable, Sendable {
    /// 手元の状態は、保存した状態になる。
    case saved(PartnerUpdate)
    /// 相手の操作が先に保存されていた。相手の状態に、自分の操作をかけ直す。
    case retrying(PartnerUpdate)
    /// 相手の操作が先に保存されていて、かけ直せる回数が残っていない。手元の状態は相手の状態になる。
    case outdated(PartnerUpdate)
    /// 手元の状態は、操作の前に戻る。
    case unavailable

    /// - Parameters:
    ///   - next: 操作したあとの状態。
    ///   - base: 操作の前の状態。サーバーから最後に受け取った状態でもある。
    ///   - failure: 保存できたときは nil。
    ///   - attempts: この保存を含めて、保存を試せる残りの回数。
    public init(
        saving next: PartnershipState,
        over base: PartnershipState,
        failure: SyncFailure?,
        unseen: UnseenUpdates,
        role: Role,
        attempts: Int
    ) {
        switch failure {
        case nil:
            self = .saved(.init(received: next, since: base, adding: unseen, to: role))
        case .outdated(let latest):
            let update = PartnerUpdate(received: latest, since: base, adding: unseen, to: role)
            self = attempts > 1 ? .retrying(update) : .outdated(update)
        case .unavailable:
            self = .unavailable
        }
    }

    /// 保存の結果で分かった、相手の操作と、まだ見ていない更新。保存できなかったときは nil。
    public var update: PartnerUpdate? {
        switch self {
        case .saved(let update), .retrying(let update), .outdated(let update): update
        case .unavailable: nil
        }
    }
}
