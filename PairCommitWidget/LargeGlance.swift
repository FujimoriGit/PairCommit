//
//  LargeGlance.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/28
//

import Domain
import SwiftUI
import WidgetKit

struct LargeGlance: View {
    let glance: Glance
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let active = glance.activeVision {
                GlanceHeading(title: active.vision.statement, role: glance.role, lineLimit: 2)
                HStack(spacing: 18) {
                    ring(for: active)
                    figures(for: active)
                }
            } else {
                SmallGlance(glance: glance, date: date)
            }
            Spacer(minLength: 0)
            week
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Private

private extension LargeGlance {
    var accent: Color {
        glance.role.accent
    }

    @ViewBuilder
    func ring(for active: Glance.ActiveVision) -> some View {
        switch glance.role {
        case .manager:
            ProgressRing(fraction: active.progress.fraction ?? 0, accent: accent) {
                if let fraction = active.progress.fraction {
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                } else {
                    Text(verbatim: "—")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                }
                Text(.widgetApprovedOfCounted(active.progress.approved, active.progress.total))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        case .player:
            ProgressRing(fraction: active.vision.elapsed(at: date) ?? 0, accent: accent) {
                remainingDays(of: active.vision)
                Text(.widgetUntilDeadline)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    func remainingDays(of vision: Vision) -> some View {
        if case .days(let days, _) = vision.countdown(at: date, in: .current), days > 0 {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(days, format: .number)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text(.widgetDaysUnit)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
            }
        } else {
            Text(vision.remainingText(at: date))
                .font(.system(.headline, design: .rounded, weight: .bold))
        }
    }

    @ViewBuilder
    func figures(for active: Glance.ActiveVision) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch glance.role {
            case .manager:
                figure(Text(glance.awaitingApproval, format: .number), label: .widgetAwaitingApproval, isAccent: true)
                figure(Text(active.vision.remainingText(at: date)), label: .widgetUntilDeadline, isAccent: false)
            case .player:
                figure(Text(active.openTasks, format: .number), label: .widgetOpenTasksLabel, isAccent: true)
                if let fraction = active.progress.fraction {
                    figure(
                        Text(fraction, format: .percent.precision(.fractionLength(0))),
                        label: .widgetVisionProgress,
                        isAccent: false
                    )
                }
            }
        }
    }

    func figure(_ value: Text, label: LocalizedStringResource, isAccent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            value
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(isAccent ? accent : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    var week: some View {
        let counts = glance.dailyActivity(days: 7, endingAt: date, in: .current)
        let scale = Double(max(counts.max() ?? 0, 3))
        return VStack(alignment: .leading, spacing: 6) {
            Text(weekTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(counts.enumerated()), id: \.offset) { _, count in
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
                        .fill(count > 0 ? AnyShapeStyle(accent.opacity(0.85)) : AnyShapeStyle(Color(.systemGray5)))
                        .frame(height: count > 0 ? 56 * Double(count) / scale : 4)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 56, alignment: .bottom)
            HStack(spacing: 6) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day, format: .dateTime.weekday(.narrow))
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(weekTitle))
        .accessibilityValue(Text(counts.map(String.init).joined(separator: ", ")))
    }

    var weekTitle: String {
        switch glance.role {
        case .manager:
            glance.partnerName.map { String(localized: .widgetPartnersWeek($0)) } ?? String(localized: .widgetSomeonesWeek)
        case .player:
            String(localized: .widgetYourWeek)
        }
    }

    var weekdays: [Date] {
        let today = Calendar.current.startOfDay(for: date)
        return (0..<7).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }
    }
}

private struct ProgressRing<Center: View>: View {
    let fraction: Double
    let accent: Color
    @ViewBuilder let center: Center

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(.systemGray5), lineWidth: 12)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                center
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(14)
        }
        .frame(width: 132, height: 132)
    }
}

#Preview("見届ける人の大きいウィジェット", as: .systemLarge) {
    GlanceWidget()
} timeline: {
    GlanceEntry(date: .now, content: .glance(.previewManager))
    GlanceEntry(date: .now, content: .glance(.previewManagerIdle))
}

#Preview("挑む人の大きいウィジェット", as: .systemLarge) {
    GlanceWidget()
} timeline: {
    GlanceEntry(date: .now, content: .glance(.previewPlayer))
    GlanceEntry(date: .now, content: .glance(.previewPlayerIdle))
}
