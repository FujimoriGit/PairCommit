//
//  NearbyMessage.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

import Foundation

/// 近くにいる相手の端末と、ペアの入った共有を受け渡すためにやり取りする知らせ。
public enum NearbyMessage: Equatable, Sendable {
    case role(Role)
    case acknowledgement
    case failure
    /// 自分の側で共有を作れなかったので、相手の側で作ってもらう。
    case handOver(Role)
    case share(URL)

    public var text: String {
        switch self {
        case .role(let role): Self.rolePrefix + role.rawValue
        case .acknowledgement: Self.acknowledgementText
        case .failure: Self.failureText
        case .handOver(let role): Self.handOverPrefix + role.rawValue
        case .share(let url): url.absoluteString
        }
    }
}

extension NearbyMessage {
    init?(_ text: String) {
        if let role = Self.role(after: Self.rolePrefix, in: text) {
            self = .role(role)
            return
        }
        switch text {
        case Self.failureText:
            self = .failure
        case Self.acknowledgementText:
            self = .acknowledgement
        case _ where text.hasPrefix(Self.handOverPrefix):
            guard let role = Self.role(after: Self.handOverPrefix, in: text) else { return nil }
            self = .handOver(role)
        default:
            guard let url = URL(string: text) else { return nil }
            self = .share(url)
        }
    }
}

// MARK: - Private

private extension NearbyMessage {
    static let acknowledgementText = "paircommit://ack"
    static let failureText = "paircommit://failed"
    static let rolePrefix = "paircommit://role/"
    static let handOverPrefix = "paircommit://hand-over/"

    static func role(after prefix: String, in text: String) -> Role? {
        guard text.hasPrefix(prefix) else { return nil }
        return Role(rawValue: String(text.dropFirst(prefix.count)))
    }
}
