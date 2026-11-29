//
//  RecordedFailures.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/24
//

import Domain

@MainActor
final class RecordedFailures: FailureRecording {
    private(set) var recorded: [any Error] = []

    func record(_ failure: any Error, during operation: String) {
        recorded.append(failure)
    }
}
