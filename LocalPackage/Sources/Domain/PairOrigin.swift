//
//  PairOrigin.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

/// 共有からつなぐペアが、前に使っていたペアか、いまペアリングで組んだペアか。つないだあとの扱いが分かれる。
public enum PairOrigin: Equatable, Sendable {
    case resumed
    case newlyPaired

    /// 共有にペアが入っていなかったときに、役割の選択に戻る理由。
    public var interruptionWithoutPair: PairingInterruption {
        switch self {
        case .resumed: .partnershipEnded
        case .newlyPaired: .partnerSetupMissing
        }
    }

    /// つないだあとに、利用者が前に組んで残っているペアを、相手の側でも終わらせるか。
    public var endsOtherPairs: Bool {
        self == .newlyPaired
    }
}
