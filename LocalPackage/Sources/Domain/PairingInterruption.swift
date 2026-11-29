//
//  PairingInterruption.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

/// 役割の選択に戻った理由。
public enum PairingInterruption: Error, Equatable, Sendable {
    case partnershipEnded
    case pairingResultMissing
    case partnerSetupMissing
}
