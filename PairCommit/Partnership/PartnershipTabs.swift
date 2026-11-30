//
//  PartnershipTabs.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/10/10
//

import Application
import Domain
import SwiftUI
import UIKit

struct PartnershipTabs: View {
    let session: PartnershipSession
    let store: PartnershipStore
    let makeCriteriaReviewing: () -> (any CriteriaReviewing)?
    let linkPreviewing: any LinkPreviewing

    @State private var destination = Destination.home
    @State private var homePath: [NotificationTarget.Detail] = []
    @State private var tasksPath = NavigationPath()
    @State private var refreshFailure: String?
    @State private var isNaming = false
    @State private var isTyping = false

    var body: some View {
        TabView(selection: $destination) {
            ForEach(Destination.allCases, id: \.self) { tab in
                Tab(tab.title, systemImage: tab.symbol, value: tab) {
                    root(of: tab)
                }
                .badge(unseenCount(on: tab))
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: destination)
        .alert(.rootRefreshFailed, isPresented: Binding(presenting: $refreshFailure)) {
            Button(.commonOk) {}
        } message: {
            Text(refreshFailure ?? "")
        }
        // 保存の結果を待たずに名前の入った状態へ切り替わるので、それで閉じると、
        // 保存に失敗して元に戻ったときに入力し直しの画面が開き直し、失敗を伝えられない
        .fullScreenCover(isPresented: $isNaming) {
            NamingScreen(store: store)
        }
        .onChange(of: isNamingRequired, initial: true) { _, isRequired in
            if isRequired {
                isNaming = true
            }
        }
        .onChange(of: session.requestedSubject, initial: true) {
            if let subject = session.takeRequestedSubject(), let target = store.state.target(of: subject) {
                open(target)
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                isTyping = true
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
                isTyping = false
            }
        }
    }
}

// MARK: - Private

private extension PartnershipTabs {
    enum Destination: CaseIterable {
        case home
        case tasks
        case history
        case settings

        var title: String {
            switch self {
            case .home: String(localized: .tabHome)
            case .tasks: String(localized: .commonTasks)
            case .history: String(localized: .commonHistory)
            case .settings: String(localized: .commonSettings)
            }
        }

        var symbol: String {
            switch self {
            case .home: "house"
            case .tasks: "checklist"
            case .history: "clock.arrow.circlepath"
            case .settings: "gearshape"
            }
        }
    }

    @ViewBuilder
    func root(of tab: Destination) -> some View {
        let mask: GestureMask = isTyping ? .subviews : .all
        switch tab {
        case .home:
            NavigationStack(path: $homePath) {
                home
                    .refreshable { await refresh() }
                    .toolbar(.hidden, for: .navigationBar)
                    .simultaneousGesture(tabSwipe, including: mask)
                    .navigationDestination(for: NotificationTarget.Detail.self) { detail in
                        TimelineView(.everyMinute) { context in
                            opened(detail, now: context.date)
                        }
                    }
            }
        case .tasks:
            NavigationStack(path: $tasksPath) {
                tasks
                    .refreshable { await refresh() }
                    .simultaneousGesture(tabSwipe, including: mask)
                    .navigationDestination(for: NotificationTarget.Detail.self) { detail in
                        TimelineView(.everyMinute) { context in
                            opened(detail, now: context.date)
                        }
                    }
            }
        case .history:
            NavigationStack {
                PartnershipHistoryView(state: store.state, role: store.role, linkPreviewing: linkPreviewing)
                    .refreshable { await refresh() }
                    .simultaneousGesture(tabSwipe, including: mask)
                    .task(id: unseenCount(on: .history)) { await store.see(unseenSubjects(on: .history)) }
            }
        case .settings:
            NavigationStack {
                PartnershipSettingsView(session: session, store: store)
                    .simultaneousGesture(tabSwipe, including: mask)
            }
        }
    }

    @ViewBuilder
    var home: some View {
        switch (store.role, store.state.activeVision) {
        case (_, .some(let vision)):
            TimelineView(.everyMinute) { context in
                HomeView(store: store, vision: vision, now: context.date, linkPreviewing: linkPreviewing)
            }
        case (.manager, .none):
            ManagerVisionView(store: store)
                .task(id: unseenCount(on: .home)) { await store.see(unseenSubjects(on: .home)) }
        case (.player, .none):
            TimelineView(.everyMinute) { context in
                PlayerVisionView(store: store, reviewing: makeCriteriaReviewing(), now: context.date)
            }
            .task(id: unseenCount(on: .home)) { await store.see(unseenSubjects(on: .home)) }
        }
    }

    func unseenCount(on tab: Destination) -> Int {
        scope(of: tab).map { store.unseen.count(in: $0, of: store.state) } ?? 0
    }

    func unseenSubjects(on tab: Destination) -> Set<Note.Subject> {
        scope(of: tab).map { store.unseen.subjects(in: $0, of: store.state) } ?? []
    }

    func scope(of tab: Destination) -> UnseenUpdates.Scope? {
        switch tab {
        case .home: .openVisions
        case .tasks: .openTasks
        case .history: .closedVisions
        case .settings: nil
        }
    }

    var tasks: some View {
        TimelineView(.everyMinute) { context in
            TaskBoardView(store: store, vision: store.state.activeVision, now: context.date)
        }
    }

    var tabSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let distance = value.translation.width
                guard abs(distance) > 80, abs(distance) > abs(value.translation.height) * 2 else { return }
                let destinations = Destination.allCases
                guard let index = destinations.firstIndex(of: destination) else { return }
                let next = index + (distance < 0 ? 1 : -1)
                guard destinations.indices.contains(next) else { return }
                withAnimation { destination = destinations[next] }
            }
    }

    @ViewBuilder
    func opened(_ detail: NotificationTarget.Detail, now: Date) -> some View {
        switch detail {
        case .task(let id):
            TaskDetailView(store: store, taskID: id, now: now, linkPreviewing: linkPreviewing)
        case .activeVision(let id):
            if let vision = store.state.activeVision, vision.id == id {
                ActiveVisionView(store: store, vision: vision, now: now, linkPreviewing: linkPreviewing)
            }
        case .closedVision(let id):
            if let closed = store.state.closedVisions.first(where: { $0.id == id }) {
                VisionHistoryView(
                    vision: closed.vision,
                    outcome: closed.outcome,
                    tasks: store.state.tasks(for: id),
                    notes: store.state.history(on: .vision(id)),
                    pairing: store.state.pairing,
                    role: store.role,
                    linkPreviewing: linkPreviewing
                )
            }
        }
    }

    func open(_ target: NotificationTarget) {
        switch target {
        case .home:
            homePath = []
            destination = .home
        case .tasks:
            tasksPath = .init()
            destination = .tasks
        case .detail(let detail):
            homePath = [detail]
            destination = .home
        }
    }

    // ペアが終わったときは最初の画面へ戻るので、入力を求めない
    var isNamingRequired: Bool {
        guard let pairing = store.state.pairing else { return false }
        return pairing.name(of: store.role) == nil
    }

    func refresh() async {
        do throws(SyncFailure) {
            try await store.refresh()
        } catch {
            refreshFailure = error.message
        }
    }
}

#Preview("ペアのタブ") {
    PartnershipTabs(
        session: .preview,
        store: .preview(role: .manager, visions: []),
        makeCriteriaReviewing: { nil },
        linkPreviewing: OfflineLinkPreviews()
    )
}
