//
//  PartnershipRootRecord.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/08/29
//

import CloudKit
import Domain
import Foundation

enum PartnershipRootRecord {
    static let type = "Pairing"

    static func decoding(_ record: CKRecord, notes: [Note] = []) throws -> PartnershipState {
        guard let data = record[Key.state] as? Data else { throw Failure.stateMissing }
        let state = try JSONDecoder().decode(StoredState.self, from: data)
        return .init(
            pairing: state.pairing.map {
                naming($0, manager: record[Key.managerName] as? String, player: record[Key.playerName] as? String)
            },
            visions: state.visions,
            tasks: state.tasks,
            notes: notes,
            lastNoteNumber: (record[Key.lastNoteNumber] as? Int) ?? 0,
            playerActivity: state.playerActivity ?? []
        )
    }

    static func creating(_ state: PartnershipState, id: CKRecord.ID) throws -> CKRecord {
        try encoding(state, into: CKRecord(recordType: type, recordID: id))
    }

    static func encoding(_ state: PartnershipState, into record: CKRecord) throws -> CKRecord {
        let unnamed = StoredState(
            pairing: state.pairing.map { naming($0, manager: nil, player: nil) },
            visions: state.visions,
            tasks: state.tasks,
            playerActivity: state.playerActivity
        )
        record[Key.state] = try JSONEncoder().encode(unnamed)
        record[Key.managerName] = state.pairing?.managerName
        record[Key.playerName] = state.pairing?.playerName
        record[Key.lastNoteNumber] = state.lastNoteNumber
        return record
    }
}

// MARK: - Private

private extension PartnershipRootRecord {
    struct StoredState: Codable {
        let pairing: Pairing?
        let visions: [Vision]
        let tasks: [TaskItem]
        // 前の版のアプリが書いた状態には無い。前の版が書き戻すと消えるが、消えても直近の動いた回数が少なく出るだけなので、
        // スキーマに項目を足して本番の環境へ反映し直すより、状態と一緒に置く
        let playerActivity: [Date]?
    }

    enum Key {
        static let state = "state"
        static let managerName = "managerName"
        static let playerName = "playerName"
        static let lastNoteNumber = "lastNoteNumber"
    }

    enum Failure: Error {
        case stateMissing
    }

    static func naming(_ pairing: Pairing, manager: String?, player: String?) -> Pairing {
        .init(
            id: pairing.id,
            ownerRole: pairing.ownerRole,
            createdAt: pairing.createdAt,
            managerName: manager,
            playerName: player
        )
    }
}
