//
//  GlanceKeeping.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Foundation

/// 相手が待っていることを、アプリを開かなくても見られる場所に残す。
public protocol GlanceKeeping: Sendable {
    /// ペアを組んでいないときは nil を渡す。
    func keep(_ glance: Glance?)
}
