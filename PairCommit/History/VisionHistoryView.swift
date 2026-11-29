//
//  VisionHistoryView.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/09/05
//

import Domain
import SwiftUI

struct VisionHistoryView: View {
    let vision: Vision
    let outcome: Vision.Outcome
    let tasks: [TaskItem]
    let notes: [Note.Entry]
    let pairing: Pairing?
    let role: Role
    let linkPreviewing: any LinkPreviewing

    var body: some View {
        Screen(role: role) {
            VisionDetail(vision: vision, note: outcome.result, noteTint: outcome.tint)
            SectionHeader(text: String(localized: .commonTasks))
            taskList
            if !notes.isEmpty {
                SectionHeader(text: String(localized: .noteSection))
                ForEach(notes) { entry in
                    row(entry)
                }
            }
        }
        .navigationTitle(.commonHistory)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Private

private extension VisionHistoryView {
    @ViewBuilder
    var taskList: some View {
        if tasks.isEmpty {
            Placeholder(
                symbol: "checklist",
                title: String(localized: .visionHistoryNoTasks)
            )
        } else {
            ForEach(tasks) { task in
                TaskSummaryRow(task: task)
            }
        }
    }

    @ViewBuilder
    func row(_ entry: Note.Entry) -> some View {
        if let judgment = entry.judgment {
            VStack(alignment: .leading, spacing: 4) {
                FeedbackBox(judgment: judgment, text: entry.note.body)
                Text(entry.note.writtenAt, format: Date.FormatStyle.monthDayTime)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
        } else {
            NoteRow(note: entry.note, pairing: pairing, role: role, linkPreviewing: linkPreviewing)
        }
    }
}

#Preview("記録のビジョン") {
    let vision = Vision.preview(status: .achieved, deadline: .preview(daysLater: -10))
    NavigationStack {
        VisionHistoryView(vision: vision, outcome: .achieved, tasks: [
            .preview(visionID: vision.id, title: "毎日30分歩く", status: .approved, reaction: .happy),
            .preview(visionID: vision.id, title: "間食をやめる", status: .cancelled, reaction: .angry),
            .preview(visionID: vision.id, title: "体重を記録する", status: .approved)
        ], notes: [], pairing: nil, role: .manager, linkPreviewing: OfflineLinkPreviews())
    }
}

#Preview("記録のビジョンのタスクの詳細") {
    let vision = Vision.preview(status: .achieved, deadline: .preview(daysLater: -10))
    NavigationStack {
        VisionHistoryView(vision: vision, outcome: .achieved, tasks: [
            .preview(
                visionID: vision.id,
                title: "毎日30分歩く",
                detail: "通勤で1駅手前で降りる。雨の日は家でステッパー",
                status: .approved,
                reaction: .happy
            ),
            .preview(visionID: vision.id, title: "体重を記録する", detail: "朝食の前に測る", status: .approved)
        ], notes: [], pairing: nil, role: .manager, linkPreviewing: OfflineLinkPreviews())
    }
}

#Preview("記録のビジョンのやりとり") {
    let vision = Vision.preview(status: .achieved, deadline: .preview(daysLater: -10))
    let state = PartnershipStore.preview(role: .manager, visions: [vision], notes: [
        .previewSendingBack(vision),
        .preview(on: .vision(vision.id), kind: .report, author: .player, number: 2, body: "最初の1か月で3kg減った"),
        .preview(on: .vision(vision.id), kind: .reminder, author: .manager, number: 3, body: "健康診断の結果も見せてほしい")
    ]).state
    NavigationStack {
        VisionHistoryView(
            vision: vision,
            outcome: .achieved,
            tasks: [.preview(visionID: vision.id, title: "毎日30分歩く", status: .approved, reaction: .happy)],
            notes: state.history(on: .vision(vision.id)),
            pairing: nil,
            role: .manager,
            linkPreviewing: OfflineLinkPreviews()
        )
    }
}
