//
//  IgnoredFailures.swift
//  PairCommitTests
//
//  Created by Daiki Fujimori on 2026/10/24
//

import Domain

struct IgnoredFailures: FailureRecording {
    func record(_ failure: any Error, during operation: String) {}
}
