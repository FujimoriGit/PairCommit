//
//  TaskDetailView.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/10
//

import Application
import Domain
import SwiftUI

struct TaskDetailView: View {
    let store: PartnershipStore
    let taskID: TaskItem.ID
    let now: Date
    let linkPreviewing: any LinkPreviewing

    @State private var editingProgress: Double?

    var body: some View {
        Screen(role: store.role, jumpsToLatest: true) {
            if let task {
                overview(of: task)
                NoteTimeline(
                    notes: store.state.exchange(on: .task(task.id)),
                    pairing: store.state.pairing,
                    role: store.role,
                    linkPreviewing: linkPreviewing
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let task {
                NoteComposer(store: store, subject: .task(task.id))
            }
        }
        .navigationTitle(.taskDetailTitle)
        .navigationBarTitleDisplayMode(.inline)
        .animation(.default, value: task)
        .animation(.default, value: store.state.notes)
        .sensoryFeedback(.selection, trigger: editingProgress) { _, value in value != nil }
        .task(id: store.unseen.count(on: .task(taskID))) { await store.see([.task(taskID)]) }
    }
}

// MARK: - Private

private extension TaskDetailView {
    var task: TaskItem? {
        store.state.tasks.first { $0.id == taskID }
    }

    func overview(of task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(task.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.role == .manager, let reaction = task.reaction {
                    Text(reaction.emoji)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                DeadlineText(task: task, now: now)
                Spacer(minLength: 8)
                Text(task.status.label)
                    .marker(task.status.tint)
            }
            TaskDetailText(task: task)
            if let feedback = store.state.feedback(on: .task(task.id)) {
                FeedbackBox(judgment: feedback.judgment, text: feedback.body)
            }
            progress(of: task)
            switch store.role {
            case .manager: ManagerTaskActions(store: store, task: task)
            case .player: PlayerTaskActions(store: store, task: task)
            }
        }
        .card(tinted: task.reaction?.tint)
    }

    @ViewBuilder
    func progress(of task: TaskItem) -> some View {
        if store.role == .manager, task.status == .todo || task.status == .reported {
            let current = editingProgress ?? Double(task.progress ?? 0)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(.taskDetailProgress)
                        .sectionTitle()
                    Spacer(minLength: 8)
                    Text(current / 100, format: .percent)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: .init(get: { current }, set: { editingProgress = $0 }), in: 0...100, step: 10) {
                    Text(.taskDetailProgress)
                } onEditingChanged: { isEditing in
                    guard !isEditing, let value = editingProgress else { return }
                    setProgress(Int(value), on: task)
                }
                // VoiceOver の調整では、触って離すことがないので編集の終わりが届かない
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 10 : -10
                    setProgress(min(max((task.progress ?? 0) + step, 0), 100), on: task)
                }
            }
        } else if let percent = task.progress {
            VStack(alignment: .leading, spacing: 4) {
                Text(.taskDetailProgress)
                    .sectionTitle()
                TaskProgressBar(percent: percent)
            }
        }
    }

    func setProgress(_ percent: Int, on task: TaskItem) {
        guard percent != task.progress else {
            editingProgress = nil
            return
        }
        Task {
            await store.send { state, role throws(ProgressError) in
                try state.settingProgress(percent, on: task.id, by: role)
            }
            editingProgress = nil
        }
    }
}

#Preview("見届ける人のタスクの詳細") {
    let vision = Vision.preview(status: .active)
    let task = TaskItem.preview(
        visionID: vision.id,
        title: "週3でジムに行く",
        detail: "筋トレ30分と有酸素20分。行けなかった週は土日に回す",
        status: .todo,
        createdBy: .manager,
        reaction: .happy,
        deadline: .preview(daysLater: 30),
        progress: 40
    )
    let notes = [
        Note.preview(on: .task(task.id), kind: .report, author: .player, number: 1, body: "今週は2回行けた。金曜に残りの1回を入れる"),
        Note.preview(on: .task(task.id), kind: .reminder, author: .manager, number: 2, body: "いいペース。金曜に行けたら教えて。フォームはこれを見て https://example.com/squat")
    ]
    NavigationStack {
        TaskDetailView(
            store: .preview(role: .manager, visions: [vision], tasks: [task], notes: notes),
            taskID: task.id,
            now: .preview,
            linkPreviewing: OfflineLinkPreviews()
        )
    }
}

#Preview("挑む人のタスクの詳細") {
    let vision = Vision.preview(status: .active)
    let task = TaskItem.preview(
        visionID: vision.id,
        title: "週3でジムに行く",
        status: .reported,
        createdBy: .manager,
        progress: 80
    )
    let notes = [
        Note.preview(
            on: .task(task.id),
            kind: .feedback(.returned),
            author: .manager,
            number: 1,
            body: "回数しか書いていないので、ジムのアプリの記録を付けて報告し直して"
        ),
        Note.preview(on: .task(task.id), kind: .reminder, author: .manager, number: 2, body: "そろそろ承認するから、どこまでやったか教えて"),
        Note.preview(on: .task(task.id), kind: .report, author: .player, number: 3, body: "4回中3回まで行けた。残りは土曜に行く")
    ]
    NavigationStack {
        TaskDetailView(
            store: .preview(role: .player, visions: [vision], tasks: [task], notes: notes),
            taskID: task.id,
            now: .preview,
            linkPreviewing: OfflineLinkPreviews()
        )
    }
}

#Preview("見届ける人の承認したタスクの詳細") {
    let vision = Vision.preview(status: .active)
    let task = TaskItem.preview(
        visionID: vision.id,
        title: "週3でジムに行く",
        status: .approved,
        createdBy: .manager,
        progress: 100
    )
    let notes = [
        Note.preview(on: .task(task.id), kind: .report, author: .player, number: 1, body: "4回行けた。アプリの記録も付けた"),
        Note.preview(
            on: .task(task.id),
            kind: .feedback(.approved),
            author: .manager,
            number: 2,
            body: "記録まで付けてくれてありがとう。来週もこのペースで"
        )
    ]
    NavigationStack {
        TaskDetailView(
            store: .preview(role: .manager, visions: [vision], tasks: [task], notes: notes),
            taskID: task.id,
            now: .preview,
            linkPreviewing: OfflineLinkPreviews()
        )
    }
}
