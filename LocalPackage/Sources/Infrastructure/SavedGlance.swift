//
//  SavedGlance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import Foundation
import WidgetKit

/// アプリとウィジェットが分け合う App Group に残す。
public struct SavedGlance: GlanceKeeping {
    public init() {}

    public func lastKept() throws -> Glance? {
        guard let data = Self.defaults?.data(forKey: Self.key) else { return nil }
        return try JSONDecoder().decode(Glance.self, from: data)
    }

    public func keep(_ glance: Glance?) {
        do {
            let data = try glance.map { try JSONEncoder().encode($0) }
            Self.defaults?.set(data, forKey: Self.key)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            Diagnostics.application.failed("glance encode", error)
        }
    }
}

// MARK: - Private

private extension SavedGlance {
    static let key = "widget.glance"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: "group.com.fujimori.PairCommit")
    }
}
