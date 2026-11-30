//
//  KeptGlance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

/// この起動のあいだに、アプリの外に残した、相手が待っていること。
public enum KeptGlance: Equatable, Sendable {
    /// この起動では、まだ残していない。
    case unknown
    case kept(Glance?)

    /// `next` を残したあとの値。いま残っているものと同じなら、残し直さないので nil。
    public func keeping(_ next: Glance?) -> Self? {
        self == .kept(next) ? nil : .kept(next)
    }
}
