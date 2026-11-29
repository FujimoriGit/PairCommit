//
//  PlayerVisionView.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/08/08
//

import Application
import Domain
import SwiftUI

struct PlayerVisionView: View {
    let store: PartnershipStore
    let reviewing: (any CriteriaReviewing)?
    let now: Date

    @State private var input: VisionInput
    @State private var review: ReviewState = .idle
    @State private var failureMessage: String?
    @State private var revising: Vision.ID?
    @State private var confirmingDiscard = false

    init(store: PartnershipStore, reviewing: (any CriteriaReviewing)? = nil, revising draft: Vision? = nil, now: Date) {
        self.store = store
        self.reviewing = reviewing
        self.now = now
        _input = State(initialValue: draft.map { VisionInput($0) } ?? .init())
        _revising = State(initialValue: draft?.id)
    }

    var body: some View {
        Screen(role: store.role) {
            PartnerLine(pairing: store.state.pairing, role: store.role)
            content
        }
        .animation(.default, value: store.state)
        .animation(.default, value: revising)
        .animation(.default, value: failureMessage)
        .sensoryFeedback(.error, trigger: failureMessage) { _, message in message != nil }
    }
}

// MARK: - Private

private extension PlayerVisionView {
    enum Stage {
        case proposed(Vision)
        case draft(Vision)
        case blank
    }

    enum ReviewState: Equatable {
        case idle
        case running
        case done(CriteriaReview)
        case failed
    }

    var stage: Stage {
        if let proposed = store.state.visions.last(where: { $0.status == .proposed }) {
            return .proposed(proposed)
        }
        if let draft = store.state.visions.last(where: { $0.status == .draft }) {
            return .draft(draft)
        }
        return .blank
    }

    @ViewBuilder
    var content: some View {
        switch stage {
        case .proposed(let vision):
            summary(of: vision, note: String(localized: .playerVisionAwaitingManager(Role.manager.label)))
        case .draft(let vision) where revising == vision.id:
            revisionForm(vision)
        case .draft(let vision):
            draftDetail(vision)
        case .blank:
            draftForm
        }
    }

    @ViewBuilder
    var draftForm: some View {
        if let achieved = store.state.lastAchievedVision {
            AchievementBanner(vision: achieved)
        }
        fields
        Button(.playerVisionSubmit(Role.manager.label), action: submit)
            .buttonStyle(.filled)
            .disabled(!input.isComplete)
        FailureNote(message: failureMessage)
    }

    @ViewBuilder
    func revisionForm(_ vision: Vision) -> some View {
        if let feedback = store.state.feedback(on: .vision(vision.id)) {
            FeedbackBox(judgment: feedback.judgment, text: feedback.body)
        }
        fields
        VStack(spacing: 10) {
            Button(.playerVisionReviseAndSubmit) { revise(vision) }
                .buttonStyle(.filled)
                .disabled(!input.isComplete)
            Button(.commonCancel) {
                revising = nil
                input = .init()
                review = .idle
                failureMessage = nil
            }
            .buttonStyle(.soft)
        }
        FailureNote(message: failureMessage)
    }

    @ViewBuilder
    var fields: some View {
        Panel(title: String(localized: .commonVision)) {
            TextField(.visionFormStatementPlaceholder, text: $input.statement, axis: .vertical)
                .lineLimit(2...4)
                .fieldBox()
        }
        Panel(title: String(localized: .commonDoneCriteria)) {
            TextField(.visionFormDoneCriteriaPlaceholder, text: $input.doneCriteria, axis: .vertical)
                .lineLimit(2...4)
                .fieldBox()
        }
        Panel(title: String(localized: .commonWhy)) {
            TextField(.visionFormWhyPlaceholder, text: $input.why, axis: .vertical)
                .lineLimit(2...4)
                .fieldBox()
        }
        Panel {
            DeadlineField(deadline: $input.deadline, now: now)
        }
        reviewSection
    }

    @ViewBuilder
    var reviewSection: some View {
        if let reviewing {
            Panel(title: String(localized: .criteriaReviewTitle)) {
                Button(.criteriaReviewRequest) {
                    requestReview(from: reviewing)
                }
                .buttonStyle(.soft)
                .disabled(!input.isComplete || review == .running)

                switch review {
                case .idle:
                    EmptyView()
                case .running:
                    ProgressView()
                        .frame(maxWidth: .infinity)
                case .done(let result):
                    Label(
                        result.advice,
                        systemImage: result.isVerifiable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.subheadline)
                    .foregroundStyle(result.isVerifiable ? .green : .orange)
                case .failed:
                    Label(String(localized: .criteriaReviewFailed), systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: [input.statement, input.doneCriteria]) {
                review = .idle
            }
        }
    }

    @ViewBuilder
    func draftDetail(_ vision: Vision) -> some View {
        VisionDetail(
            vision: vision,
            note: String(localized: .playerVisionSentBack(Role.manager.label)),
            feedback: store.state.feedback(on: .vision(vision.id))
        )
        VStack(spacing: 10) {
            Button(.playerVisionSubmit(Role.manager.label)) {
                perform { state, role throws(VisionProposalError) in try state.proposingVision(vision.id, by: role) }
            }
            .buttonStyle(.filled)
            Button(.playerVisionRevise) {
                input = .init(vision)
                review = .idle
                failureMessage = nil
                revising = vision.id
            }
            .buttonStyle(.soft)
            Button(.playerVisionWithdraw, role: .destructive) {
                confirmingDiscard = true
            }
            .buttonStyle(.soft(feedback: .lightImpact))
        }
        .confirmationDialog(.playerVisionWithdrawConfirmationTitle, isPresented: $confirmingDiscard) {
            Button(.playerVisionWithdraw, role: .destructive) {
                Haptic.warning.play()
                perform { state, role throws(VisionDiscardingError) in try state.discardingVision(vision.id, by: role) }
            }
        } message: {
            Text(.playerVisionWithdrawConfirmationMessage)
        }
        FailureNote(message: failureMessage)
    }

    @ViewBuilder
    func summary(of vision: Vision, note: String) -> some View {
        VisionDetail(vision: vision, note: note, feedback: store.state.feedback(on: .vision(vision.id)))
        FailureNote(message: failureMessage)
    }

    func requestReview(from reviewing: any CriteriaReviewing) {
        let entered = input
        review = .running
        Task {
            let result: ReviewState
            do throws(ReviewFailure) {
                result = .done(try await reviewing.review(statement: entered.statement, doneCriteria: entered.doneCriteria))
            } catch {
                result = .failed
            }
            guard input.statement == entered.statement, input.doneCriteria == entered.doneCriteria else { return }
            review = result
        }
    }

    func submit() {
        let content = input.content
        failureMessage = nil
        Task {
            do throws(PartnershipFailure<VisionDraftingError>) {
                try await store.perform { state, role throws(VisionDraftingError) in
                    try state.submittingVision(content, by: role).state
                }
                failureMessage = nil
                input = .init()
                review = .idle
            } catch {
                failureMessage = error.message
            }
        }
    }

    func revise(_ vision: Vision) {
        let content = input.content
        failureMessage = nil
        Task {
            do throws(PartnershipFailure<VisionRevisionError>) {
                try await store.perform { state, role throws(VisionRevisionError) in
                    try state.resubmittingVision(vision.id, as: content, by: role)
                }
                failureMessage = nil
                input = .init()
                review = .idle
                revising = nil
            } catch {
                failureMessage = error.message
            }
        }
    }

    func perform<Rejection: PresentableError>(
        _ transform: @escaping @Sendable (PartnershipState, Role) throws(Rejection) -> PartnershipState
    ) {
        failureMessage = nil
        Task {
            do throws(PartnershipFailure<Rejection>) {
                try await store.perform(transform)
                failureMessage = nil
            } catch {
                failureMessage = error.message
            }
        }
    }
}

#Preview("プレイヤーの起案前") {
    NavigationStack {
        PlayerVisionView(store: .preview(role: .player, visions: []), now: .preview)
    }
}

#Preview("プレイヤーの提出待ち") {
    let draft = Vision.preview(status: .draft, deadline: .preview)
    NavigationStack {
        PlayerVisionView(
            store: .preview(role: .player, visions: [draft], notes: [.previewSendingBack(draft)]),
            now: .preview
        )
    }
}

#Preview("プレイヤーの書き直し") {
    let draft = Vision.preview(
        status: .draft,
        deadline: .preview(daysLater: 30),
        why: "次の健康診断で再検査を言い渡されたくない"
    )
    NavigationStack {
        PlayerVisionView(
            store: .preview(role: .player, visions: [draft], notes: [.previewSendingBack(draft)]),
            revising: draft,
            now: .preview
        )
    }
}

#Preview("プレイヤーの期限が過ぎた起案の書き直し") {
    let draft = Vision.preview(status: .draft, deadline: .preview(daysLater: -3))
    NavigationStack {
        PlayerVisionView(
            store: .preview(role: .player, visions: [draft], notes: [.previewSendingBack(draft)]),
            revising: draft,
            now: .preview
        )
    }
}

#Preview("プレイヤーの承認待ち") {
    NavigationStack {
        PlayerVisionView(store: .preview(role: .player, visions: [.preview(status: .proposed)]), now: .preview)
    }
}

#Preview("プレイヤーの達成直後") {
    NavigationStack {
        PlayerVisionView(store: .preview(role: .player, visions: [.preview(status: .achieved)]), now: .preview)
    }
}

#Preview("プレイヤーの下読みつき起案") {
    NavigationStack {
        PlayerVisionView(
            store: .preview(role: .player, visions: []),
            reviewing: PreviewCriteriaReview(),
            now: .preview
        )
    }
}
