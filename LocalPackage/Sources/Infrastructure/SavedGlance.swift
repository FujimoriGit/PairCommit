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

    // 読むのはウィジェットで、ウィジェットは iCloud の権限を持たないので、失敗を診断の記録に送らずに返す
    public func lastKept() throws -> Glance? {
        guard let data = Self.defaults?.data(forKey: Self.key) else { return nil }
        return try JSONDecoder().decode(Glance.self, from: data)
    }

    public func keep(_ glance: Glance?) {
        let data: Data?
        do {
            data = try glance.map { try Self.encoder.encode($0) }
        } catch {
            Diagnostics.application.failed("glance encode", error)
            return
        }
        guard data != Self.defaults?.data(forKey: Self.key) else { return }
        Self.defaults?.set(data, forKey: Self.key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Private

private extension SavedGlance {
    static let key = "widget.glance"

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: "group.com.fujimori.PairCommit")
    }
}
