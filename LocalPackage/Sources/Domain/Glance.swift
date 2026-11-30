//
//  Glance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Foundation

/// アプリを開かなくても見られるように出す、相手が待っていること。
public struct Glance: Sendable, Equatable, Codable {
    public struct ActiveVision: Sendable, Equatable, Codable {
        public let vision: Vision
        public let approvedTasks: Int
        public let countedTasks: Int
        public let openTasks: Int

        public init(vision: Vision, approvedTasks: Int, countedTasks: Int, openTasks: Int) {
            self.vision = vision
            self.approvedTasks = approvedTasks
            self.countedTasks = countedTasks
            self.openTasks = openTasks
        }

        public var progress: Vision.Progress {
            .init(approved: approvedTasks, total: countedTasks)
        }
    }

    public let role: Role
    public let partnerName: String?
    /// 挑む人が承認を待っている、提出されたビジョンと完了報告の数。
    public let awaitingApproval: Int
    public let activeVision: ActiveVision?
    /// 挑む人が動いた時刻。
    public let playerActivity: [Date]

    public init(role: Role, partnerName: String?, awaitingApproval: Int, activeVision: ActiveVision?, playerActivity: [Date]) {
        self.role = role
        self.partnerName = partnerName
        self.awaitingApproval = awaitingApproval
        self.activeVision = activeVision
        self.playerActivity = playerActivity
    }

    /// `now` を含む日を最後にした `days` 日の、挑む人が動いた回数。古い日から並ぶ。
    public func dailyActivity(days: Int, endingAt now: Date, in calendar: Calendar) -> [Int] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().map { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return 0 }
            return playerActivity.filter { calendar.isDate($0, inSameDayAs: day) }.count
        }
    }

    /// 出すものが時刻だけで変わるところで、出し直す時刻。`now` から古い順に並ぶ。
    public static func refreshDates(showing glance: Self?, after now: Date, in calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let midnights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let overdue = [glance?.activeVision?.vision.overdueStart].compactMap { $0 }.filter { $0 > now }
        return ([now] + midnights + overdue).sorted()
    }
}

extension PartnershipState {
    /// ペアを組んでいなければ nil。
    public func glance(for role: Role) -> Glance? {
        guard let pairing else { return nil }
        let visions = visions.filter { $0.status == .proposed }.count
        let reports = tasks.filter { $0.status == .reported }.count
        return .init(
            role: role,
            partnerName: pairing.name(of: role.counterpart),
            awaitingApproval: visions + reports,
            activeVision: activeVision.map { vision in
                let progress = progress(of: vision.id)
                return .init(
                    vision: vision,
                    approvedTasks: progress.approved,
                    countedTasks: progress.total,
                    openTasks: tasks(for: vision.id).filter { $0.status == .todo }.count
                )
            },
            playerActivity: playerActivity
        )
    }
}
