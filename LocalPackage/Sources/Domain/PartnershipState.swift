//
//  PartnershipState.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/07/04
//

import Foundation

public struct PartnershipState: Sendable, Codable, Equatable {
    public let pairing: Pairing?
    public let visions: [Vision]
    public let tasks: [TaskItem]
    /// 書いた順に並ぶ。
    public let notes: [Note]
    /// 最後に書かれた書き込みの番号。まだ無ければ 0。
    public let lastNoteNumber: Int
    /// 挑む人がタスクを起案した・完了を報告した・書き込んだ時刻。直近8日の分だけ残る。
    public let playerActivity: [Date]

    public init(
        pairing: Pairing? = nil,
        visions: [Vision] = [],
        tasks: [TaskItem] = [],
        notes: [Note] = [],
        lastNoteNumber: Int = 0,
        playerActivity: [Date] = []
    ) {
        self.pairing = pairing
        self.visions = visions
        self.tasks = tasks
        self.notes = notes.sorted { $0.number < $1.number }
        self.lastNoteNumber = lastNoteNumber
        self.playerActivity = playerActivity
    }

    // 書き込みを持つ前の版が残した状態も読めるよう、無い項目は空として読む
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            pairing: try container.decodeIfPresent(Pairing.self, forKey: .pairing),
            visions: try container.decode([Vision].self, forKey: .visions),
            tasks: try container.decode([TaskItem].self, forKey: .tasks),
            notes: try container.decodeIfPresent([Note].self, forKey: .notes) ?? [],
            lastNoteNumber: try container.decodeIfPresent(Int.self, forKey: .lastNoteNumber) ?? 0,
            playerActivity: try container.decodeIfPresent([Date].self, forKey: .playerActivity) ?? []
        )
    }

    public var activeVision: Vision? {
        visions.first { $0.status == .active }
    }

    public func tasks(for visionID: Vision.ID) -> [TaskItem] {
        tasks.filter { $0.visionID == visionID }
    }

    public var lastAchievedVision: Vision? {
        visions.last { $0.status == .achieved }
    }

    public var closedVisions: [ClosedVision] {
        visions.compactMap(ClosedVision.init).sorted { $0.vision.createdAt > $1.vision.createdAt }
    }

    public func notes(on subject: Note.Subject) -> [Note] {
        notes.filter { $0.subject == subject }
    }

    /// 2人のやりとりとして並べる書き込み。どの判断に添えたかが分かるフィードバックは含まない。
    public func exchange(on subject: Note.Subject) -> [Note] {
        notes(on: subject).filter { feedbackJudgment(of: $0) == nil }
    }

    /// 承認・差し戻し・取り消しに添えた言葉も含めて、書いた順に並べた書き込み。
    public func history(on subject: Note.Subject) -> [Note.Entry] {
        notes(on: subject).map { note in
            .init(note: note, judgment: feedbackJudgment(of: note))
        }
    }

    /// 見届ける人が、いま効いている承認・差し戻し・取り消しに添えた言葉。
    /// 差し戻しの理由は、相手が出し直したあとも、次に判断するまで残る。
    public func feedback(on subject: Note.Subject) -> Note.Feedback? {
        // 差し戻しの理由は出し直すたびに必須なので、最後のものがいつも今の判断のもの。取り消しは理由なしでもできるので、取り消した時点より前の理由は今回のものではない。
        let current: (judgment: Note.Judgment, since: Date)? = switch subject {
        case .vision(let id):
            switch vision(id)?.status {
            case .draft, .proposed: (.returned, .distantPast)
            case .active, .achieved, .abandoned, nil: nil
            }
        case .task(let id):
            task(id).flatMap { task in
                switch task.status {
                case .todo, .reported: (.returned, .distantPast)
                case .approved: (.approved, .distantPast)
                case .cancelled: (.cancelled, task.statusChangedAt)
                case .proposed: nil
                }
            }
        }
        guard let current,
              let note = notes(on: subject).last(where: { feedbackJudgment(of: $0) == current.judgment }),
              note.writtenAt >= current.since else { return nil }
        return .init(judgment: current.judgment, body: note.body)
    }
}

// MARK: - ペアリング

extension PartnershipState {
    public func establishingPairing(
        ownerRole: Role,
        id: UUID = UUID(),
        now: Date = Date()
    ) throws(PairingEstablishmentError) -> Self {
        guard pairing == nil else { throw .alreadyPaired }
        return .init(
            pairing: Pairing(id: id, ownerRole: ownerRole, createdAt: now),
            visions: visions,
            tasks: tasks,
            notes: notes,
            lastNoteNumber: lastNoteNumber,
            playerActivity: playerActivity
        )
    }

    /// 自分の名前を決める。決められるのは操作した本人の名前だけ。
    public func naming(_ name: String, by role: Role) throws(NamingError) -> Self {
        guard let pairing else { throw .notPaired }
        guard let name = nonBlank(name) else { throw .blankName }
        return .init(
            pairing: pairing.naming(role, as: name),
            visions: visions,
            tasks: tasks,
            notes: notes,
            lastNoteNumber: lastNoteNumber,
            playerActivity: playerActivity
        )
    }
}

// MARK: - Vision 操作

extension PartnershipState {
    public func draftingVision(
        _ content: Vision.Content,
        by role: Role,
        id: UUID = UUID(),
        now: Date = Date()
    ) throws(VisionDraftingError) -> (state: Self, visionID: Vision.ID) {
        let vision = try newVision(content, by: role, id: id, status: .draft, now: now)
        return (updating(visions: visions + [vision]), vision.id)
    }

    public func revisingVision(
        _ id: Vision.ID,
        to content: Vision.Content,
        by role: Role,
        now: Date = Date()
    ) throws(VisionRevisionError) -> Self {
        try revising(id, to: content, into: .draft, by: role, now: now)
    }

    /// 書いたビジョンを、下書きを経ずに管理者へ提出する。
    public func submittingVision(
        _ content: Vision.Content,
        by role: Role,
        id: UUID = UUID(),
        now: Date = Date()
    ) throws(VisionDraftingError) -> (state: Self, visionID: Vision.ID) {
        let vision = try newVision(content, by: role, id: id, status: .proposed, now: now)
        return (updating(visions: visions + [vision]), vision.id)
    }

    /// 差し戻されたビジョンを書き直し、そのまま提出し直す。
    public func resubmittingVision(
        _ id: Vision.ID,
        as content: Vision.Content,
        by role: Role,
        now: Date = Date()
    ) throws(VisionRevisionError) -> Self {
        try revising(id, to: content, into: .proposed, by: role, now: now)
    }

    public func discardingVision(_ id: Vision.ID, by role: Role) throws(VisionDiscardingError) -> Self {
        guard role == .player else { throw .notPlayer }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .draft else { throw .notDraft }
        return updating(
            visions: visions.filter { $0.id != id },
            notes: notes.filter { $0.subject != .vision(id) }
        )
    }

    public func proposingVision(_ id: Vision.ID, by role: Role, now: Date = Date()) throws(VisionProposalError) -> Self {
        guard role == .player else { throw .notPlayer }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .draft else { throw .notDraft }
        guard isUpcoming(vision.deadline, at: now) else { throw .pastDeadline }
        return replacing(vision.with(status: .proposed))
    }

    public func approvingVision(_ id: Vision.ID, by role: Role, now: Date = Date()) throws(VisionApprovalError) -> Self {
        guard role == .manager else { throw .notManager }
        guard activeVision == nil else { throw .activeVisionExists }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .proposed else { throw .notProposed }
        guard isUpcoming(vision.deadline, at: now) else { throw .pastDeadline }
        return replacing(vision.with(status: .active))
    }

    /// `feedback` は空白だけにはできない。
    public func rejectingVision(
        _ id: Vision.ID,
        feedback: String,
        by role: Role,
        noteID: UUID = UUID(),
        now: Date = Date()
    ) throws(VisionRejectionError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .proposed else { throw .notProposed }
        guard let feedback = nonBlank(feedback) else { throw .blankFeedback }
        return replacing(vision.with(status: .draft))
            .appendingNote(feedback, kind: .feedback(.returned), on: .vision(id), by: role, id: noteID, now: now)
    }

    public func closingVision(
        _ id: Vision.ID,
        as outcome: Vision.Outcome,
        by role: Role,
        now: Date = Date()
    ) throws(VisionClosingError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .active else { throw .notActive }
        let cancelled = tasks.map { task in
            task.visionID == id && task.status.isOpen ? task.with(status: .cancelled, at: now) : task
        }
        return replacing(vision.with(status: outcome.status)).updating(tasks: cancelled)
    }
}

// MARK: - タスク操作

extension PartnershipState {
    public func creatingTask(
        title: String,
        detail: String? = nil,
        deadline: Date? = nil,
        by role: Role,
        id: UUID = UUID(),
        now: Date = Date()
    ) throws(TaskCreationError) -> (state: Self, taskID: TaskItem.ID) {
        guard let vision = activeVision else { throw .noActiveVision }
        guard let title = nonBlank(title) else { throw .blankTitle }
        guard isUpcoming(deadline, at: now) else { throw .pastDeadline }
        let task = TaskItem(
            id: id,
            visionID: vision.id,
            title: title,
            detail: nonBlank(detail),
            status: role == .manager ? .todo : .proposed,
            createdBy: role,
            reaction: nil,
            deadline: deadline,
            createdAt: now,
            statusChangedAt: now
        )
        let created = updating(tasks: tasks + [task])
        return (role == .player ? created.recordingPlayerActivity(at: now) : created, task.id)
    }

    public func adoptingTask(_ id: TaskItem.ID, by role: Role, now: Date = Date()) throws(TaskAdoptionError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .proposed else { throw .notProposed }
        guard isUpcoming(task.deadline, at: now) else { throw .pastDeadline }
        return replacing(task.with(status: .todo, at: now))
    }

    public func reportingTask(_ id: TaskItem.ID, by role: Role, now: Date = Date()) throws(TaskReportError) -> Self {
        guard role == .player else { throw .notPlayer }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .todo else { throw .notTodo }
        return replacing(task.with(status: .reported, at: now)).recordingPlayerActivity(at: now)
    }

    /// `feedback` が空白だけなら、フィードバックは残さない。
    public func approvingTask(
        _ id: TaskItem.ID,
        feedback: String? = nil,
        by role: Role,
        noteID: UUID = UUID(),
        now: Date = Date()
    ) throws(TaskApprovalError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .reported else { throw .notReported }
        let approved = replacing(task.with(status: .approved, at: now))
        guard let feedback = nonBlank(feedback) else { return approved }
        return approved.appendingNote(feedback, kind: .feedback(.approved), on: .task(id), by: role, id: noteID, now: now)
    }

    /// `feedback` は空白だけにはできない。
    public func returningTask(
        _ id: TaskItem.ID,
        feedback: String,
        by role: Role,
        noteID: UUID = UUID(),
        now: Date = Date()
    ) throws(TaskReturnError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .reported else { throw .notReported }
        guard let feedback = nonBlank(feedback) else { throw .blankFeedback }
        return replacing(task.with(status: .todo, at: now))
            .appendingNote(feedback, kind: .feedback(.returned), on: .task(id), by: role, id: noteID, now: now)
    }

    /// 取り消すときに理由が要るタスクでは、`feedback` を空白だけにはできない。ほかのタスクでは、空白だけなら理由は残さない。
    public func cancellingTask(
        _ id: TaskItem.ID,
        feedback: String? = nil,
        by role: Role,
        noteID: UUID = UUID(),
        now: Date = Date()
    ) throws(TaskCancellationError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status.isOpen else { throw .alreadyClosed }
        let cancelled = replacing(task.with(status: .cancelled, at: now))
        guard let feedback = nonBlank(feedback) else {
            guard !task.status.requiresCancellationReason else { throw .blankFeedback }
            return cancelled
        }
        return cancelled.appendingNote(feedback, kind: .feedback(.cancelled), on: .task(id), by: role, id: noteID, now: now)
    }

    /// 取り消したタスクを、取り消す前の状態に戻す。戻せるのは、ビジョンが進行中の間だけ。
    public func restoringTask(_ id: TaskItem.ID, by role: Role, now: Date = Date()) throws(TaskRestorationError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .cancelled, task.visionID == activeVision?.id,
              let previous = task.cancelledFrom, previous.isOpen else {
            throw .notRestorable
        }
        return replacing(task.with(status: previous, at: now))
    }

    public func settingReaction(_ reaction: Reaction?, on id: TaskItem.ID, by role: Role) throws(ReactionError) -> Self {
        guard role == .player else { throw .notPlayer }
        guard let task = self.task(id) else { throw .taskNotFound }
        return replacing(task.with(reaction: reaction))
    }

    /// タスクの進捗率（0〜100）を決める。決められるのは、採用してから承認するまでの間だけ。
    public func settingProgress(_ percent: Int, on id: TaskItem.ID, by role: Role) throws(ProgressError) -> Self {
        guard role == .manager else { throw .notManager }
        guard let task = self.task(id) else { throw .taskNotFound }
        guard task.status == .todo || task.status == .reported else { throw .notInProgress }
        guard (0...100).contains(percent) else { throw .outOfRange }
        return replacing(task.with(progress: percent))
    }
}

// MARK: - 書き込み

extension PartnershipState {
    /// 閉じていないビジョンか、進行中のビジョンのタスクに書き込む。挑む人の書き込みは状況報告に、見届ける人の書き込みは催促になる。
    public func writingNote(
        _ body: String,
        on subject: Note.Subject,
        by role: Role,
        id: UUID = UUID(),
        now: Date = Date()
    ) throws(NoteWritingError) -> Self {
        guard let body = nonBlank(body) else { throw .blankBody }
        switch subject {
        case .vision(let visionID):
            guard let vision = self.vision(visionID) else { throw .subjectNotFound }
            guard vision.outcome == nil else { throw .subjectClosed }
        case .task(let taskID):
            guard let task = self.task(taskID) else { throw .subjectNotFound }
            guard task.visionID == activeVision?.id else { throw .subjectClosed }
        }
        let kind: Note.Kind = switch role {
        case .player: .report
        case .manager: .reminder
        }
        let written = appendingNote(body, kind: kind, on: subject, by: role, id: id, now: now)
        return role == .player ? written.recordingPlayerActivity(at: now) : written
    }
}

// MARK: - 催促

extension PartnershipState {
    public func nudges(
        for role: Role,
        now: Date = Date(),
        in calendar: Calendar = .current,
        dueSoonWithin: TimeInterval = Nudge.dueSoonWithin,
        approvalStalledAfter: TimeInterval = Nudge.approvalStalledAfter
    ) -> [Nudge] {
        let windows = nudgeWindows(
            for: role,
            now: now,
            in: calendar,
            dueSoonWithin: dueSoonWithin,
            approvalStalledAfter: approvalStalledAfter
        )
        return windows
            .filter { $0.startsAt < now && now <= ($0.endsAt ?? .distantFuture) }
            .map(\.nudge)
    }

    /// まだ始まっていない催促と、それが始まる時刻。その時刻を過ぎると `nudges(for:now:)` に現れる。
    public func upcomingNudges(
        for role: Role,
        now: Date = Date(),
        in calendar: Calendar = .current,
        dueSoonWithin: TimeInterval = Nudge.dueSoonWithin,
        approvalStalledAfter: TimeInterval = Nudge.approvalStalledAfter
    ) -> [Nudge: Date] {
        let windows = nudgeWindows(
            for: role,
            now: now,
            in: calendar,
            dueSoonWithin: dueSoonWithin,
            approvalStalledAfter: approvalStalledAfter
        )
        return Dictionary(
            windows.filter { $0.startsAt >= now }.map { ($0.nudge, $0.startsAt) },
            uniquingKeysWith: { first, _ in first }
        )
    }
}

// MARK: - 相手の操作

extension PartnershipState {
    /// `previous` からこの状態までに、相手が `role` に向けて行った操作。
    /// `previous` が無いとき（この端末でペアを使い始めるとき）と、別のペアの状態と比べたときは空。
    public func partnerActions(since previous: Self?, for role: Role) -> [PartnerAction] {
        guard let previous, pairing?.id == previous.pairing?.id else { return [] }
        let added = notes.filter { note in !previous.notes.contains { $0.id == note.id } }
        let visionActions = visions.compactMap { vision in
            action(
                on: vision,
                from: previous.visions.first { $0.id == vision.id }?.status,
                feedback: added.last { $0.isFeedback && $0.subject == .vision(vision.id) }?.id
            )
        }
        let taskActions = tasks.flatMap { task in
            actions(
                on: task,
                from: previous.tasks.first { $0.id == task.id },
                feedback: added.last { $0.isFeedback && $0.subject == .task(task.id) }?.id
            )
        }
        let attached = Set((visionActions + taskActions).compactMap(\.feedback))
        let noteActions = added
            .filter { !attached.contains($0.id) }
            .map { PartnerAction.noteWritten($0.id, on: $0.subject, author: $0.author) }
        return (visionActions + taskActions + noteActions).filter { $0.recipient == role }
    }
}

// MARK: - Private

private extension PartnershipState {
    struct NudgeWindow {
        let nudge: Nudge
        let startsAt: Date
        let endsAt: Date?
    }

    func nudgeWindows(
        for role: Role,
        now: Date,
        in calendar: Calendar,
        dueSoonWithin: TimeInterval,
        approvalStalledAfter: TimeInterval
    ) -> [NudgeWindow] {
        guard let vision = activeVision else { return [] }

        var found: [NudgeWindow] = []
        if let deadline = vision.deadline {
            found.append(.init(nudge: .visionOverdue(vision.id), startsAt: deadline, endsAt: nil))
        }
        for task in tasks(for: vision.id) {
            switch task.status {
            case .todo:
                if let deadline = task.deadline {
                    found.append(.init(nudge: .taskOverdue(task.id), startsAt: deadline, endsAt: nil))
                    found.append(.init(
                        nudge: .taskDueSoon(task.id),
                        startsAt: deadline.addingTimeInterval(-dueSoonWithin),
                        endsAt: deadline
                    ))
                }
            case .reported:
                found.append(.init(
                    nudge: .approvalStalled(task.id),
                    startsAt: task.statusChangedAt.addingTimeInterval(approvalStalledAfter),
                    endsAt: nil
                ))
            case .proposed, .approved, .cancelled:
                break
            }
        }
        found += stalledWindows(on: vision, now: now, in: calendar)
        return found.filter { $0.nudge.recipient == role }
    }

    func stalledWindows(on vision: Vision, now: Date, in calendar: Calendar) -> [NudgeWindow] {
        let visionTasks = tasks(for: vision.id)
        guard visionTasks.contains(where: { $0.status == .todo }) else { return [] }
        let visionNotes = notes.filter { note in
            switch note.subject {
            case .vision(let id): id == vision.id
            case .task(let id): visionTasks.contains { $0.id == id }
            }
        }
        let playerNotes = visionNotes.filter { $0.author == .player }.map(\.writtenAt)
        let managerNotes = visionNotes.filter { $0.author == .manager }.map(\.writtenAt)
        guard let playerMoved = (visionTasks.map(\.statusChangedAt) + playerNotes).max() else { return [] }
        let managerCheckedIn = max(playerMoved, managerNotes.max() ?? playerMoved)
        let reportDue = Self.stalledReminders(after: playerMoved, now: now, in: calendar).map {
            NudgeWindow(nudge: .progressReportDue(vision.id, on: $0.startsAt), startsAt: $0.startsAt, endsAt: $0.endsAt)
        }
        let checkIn = Self.stalledReminders(after: managerCheckedIn, now: now, in: calendar).map {
            NudgeWindow(nudge: .checkInDue(vision.id, on: $0.startsAt), startsAt: $0.startsAt, endsAt: $0.endsAt)
        }
        return reportDue + checkIn
    }

    static func stalledReminders(
        after movedAt: Date,
        now: Date,
        in calendar: Calendar
    ) -> [(startsAt: Date, endsAt: Date)] {
        guard let first = calendar.nextDate(
            after: movedAt.addingTimeInterval(Nudge.stalledAfter),
            matching: DateComponents(hour: Nudge.stalledReminderHour, minute: 0, second: 0),
            matchingPolicy: .nextTime
        ) else { return [] }
        let (firstShown, count) = first < now
            ? (max(0, calendar.dateComponents([.day], from: first, to: now).day ?? 0), Nudge.stalledRemindersAhead + 1)
            : (0, Nudge.stalledRemindersAhead)
        let starts = (firstShown...(firstShown + count)).compactMap {
            calendar.date(byAdding: .day, value: $0, to: first)
        }
        return zip(starts, starts.dropFirst()).map { (startsAt: $0, endsAt: $1) }
    }

    func action(on vision: Vision, from before: Vision.Status?, feedback: Note.ID?) -> PartnerAction? {
        guard vision.status != before else { return nil }
        switch vision.status {
        case .proposed: return .visionProposed(vision.id)
        case .active: return .visionApproved(vision.id)
        case .draft: return before == .proposed ? .visionReturned(vision.id, feedback: feedback) : nil
        case .achieved, .abandoned: return vision.outcome.map { .visionClosed(vision.id, $0) }
        }
    }

    func actions(on task: TaskItem, from previous: TaskItem?, feedback: Note.ID?) -> [PartnerAction] {
        let creation: PartnerAction? = switch (previous, task.createdBy) {
        case (nil, .manager): .taskAdded(task.id)
        case (nil, .player): .taskProposed(task.id)
        case (.some, _): nil
        }
        let reaction = task.reaction.flatMap { $0 == previous?.reaction ? nil : PartnerAction.reactionChanged(task.id, $0) }
        let progress = task.progress.flatMap { $0 == previous?.progress ? nil : PartnerAction.progressChanged(task.id, $0) }
        let before = previous?.status ?? (task.createdBy == .manager ? .todo : .proposed)
        return [creation, statusAction(on: task, from: before, feedback: feedback), reaction, progress].compactMap { $0 }
    }

    func statusAction(on task: TaskItem, from before: TaskItem.Status, feedback: Note.ID?) -> PartnerAction? {
        guard task.status != before else { return nil }
        switch (before, task.status) {
        case (.cancelled, _): return nil
        case (.proposed, .todo): return .taskAdopted(task.id)
        case (.reported, .todo): return .taskReturned(task.id, feedback: feedback)
        case (_, .reported): return .taskReported(task.id)
        case (_, .approved): return .taskApproved(task.id, feedback: feedback)
        case (_, .cancelled): return task.visionID == activeVision?.id ? .taskCancelled(task.id, feedback: feedback) : nil
        case (_, .proposed), (_, .todo): return nil
        }
    }

    func updating(
        visions: [Vision]? = nil,
        tasks: [TaskItem]? = nil,
        notes: [Note]? = nil,
        lastNoteNumber: Int? = nil,
        playerActivity: [Date]? = nil
    ) -> Self {
        .init(
            pairing: pairing,
            visions: visions ?? self.visions,
            tasks: tasks ?? self.tasks,
            notes: notes ?? self.notes,
            lastNoteNumber: lastNoteNumber ?? self.lastNoteNumber,
            playerActivity: playerActivity ?? self.playerActivity
        )
    }

    func appendingNote(
        _ body: String,
        kind: Note.Kind,
        on subject: Note.Subject,
        by role: Role,
        id: UUID,
        now: Date
    ) -> Self {
        let note = Note(
            id: id,
            subject: subject,
            kind: kind,
            author: role,
            number: lastNoteNumber + 1,
            body: body,
            writtenAt: now
        )
        return updating(notes: notes + [note], lastNoteNumber: note.number)
    }

    // 数えるのは直近7日の0時からなので、夏時間で1日が長い日があっても足りるよう8日前まで残す
    func recordingPlayerActivity(at now: Date) -> Self {
        let cutoff = now.addingTimeInterval(-8 * 24 * 60 * 60)
        return updating(playerActivity: playerActivity.filter { $0 > cutoff } + [now])
    }

    func vision(_ id: Vision.ID) -> Vision? {
        visions.first { $0.id == id }
    }

    func task(_ id: TaskItem.ID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    func feedbackJudgment(of note: Note) -> Note.Judgment? {
        guard case .feedback(let judgment) = note.kind else { return nil }
        switch note.subject {
        case .vision: return .returned
        case .task: return judgment
        }
    }

    func replacing(_ vision: Vision) -> Self {
        updating(visions: visions.map { $0.id == vision.id ? vision : $0 })
    }

    func replacing(_ task: TaskItem) -> Self {
        updating(tasks: tasks.map { $0.id == task.id ? task : $0 })
    }

    func nonBlank(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    func isUpcoming(_ deadline: Date?, at now: Date) -> Bool {
        deadline.map { $0 > now } ?? true
    }

    func newVision(
        _ content: Vision.Content,
        by role: Role,
        id: UUID,
        status: Vision.Status,
        now: Date
    ) throws(VisionDraftingError) -> Vision {
        guard role == .player else { throw .notPlayer }
        guard let statement = nonBlank(content.statement) else { throw .blankStatement }
        guard let doneCriteria = nonBlank(content.doneCriteria) else { throw .blankDoneCriteria }
        guard isUpcoming(content.deadline, at: now) else { throw .pastDeadline }
        return Vision(
            id: id,
            statement: statement,
            doneCriteria: doneCriteria,
            deadline: content.deadline,
            why: nonBlank(content.why),
            status: status,
            createdAt: now
        )
    }

    func revising(
        _ id: Vision.ID,
        to content: Vision.Content,
        into status: Vision.Status,
        by role: Role,
        now: Date
    ) throws(VisionRevisionError) -> Self {
        guard role == .player else { throw .notPlayer }
        guard let statement = nonBlank(content.statement) else { throw .blankStatement }
        guard let doneCriteria = nonBlank(content.doneCriteria) else { throw .blankDoneCriteria }
        guard isUpcoming(content.deadline, at: now) else { throw .pastDeadline }
        guard let vision = self.vision(id) else { throw .visionNotFound }
        guard vision.status == .draft else { throw .notDraft }
        let revised = vision
            .with(statement: statement, doneCriteria: doneCriteria, deadline: content.deadline, why: nonBlank(content.why))
            .with(status: status)
        return replacing(revised)
    }
}
