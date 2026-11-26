//
//  Screen.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/09/21
//

import Domain
import SwiftUI

struct Screen<Content: View>: View {
    let role: Role
    /// 末尾にやりとりが続く画面で true にする。スクロールのインジケータと、末尾まで戻るボタンを出す。
    let jumpsToLatest: Bool
    let content: Content

    @State private var position = ScrollPosition(edge: .top)
    @State private var isAtEnd = true

    init(role: Role, jumpsToLatest: Bool = false, @ViewBuilder content: () -> Content) {
        self.role = role
        self.jumpsToLatest = jumpsToLatest
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(jumpsToLatest ? .automatic : .hidden)
        .onScrollGeometryChange(for: Bool.self, of: \.reachesEnd) { _, newValue in
            isAtEnd = newValue
        }
        .overlay(alignment: .bottomTrailing) {
            ZStack {
                if jumpsToLatest, !isAtEnd {
                    jumpButton
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.default, value: isAtEnd)
        }
        .background(Backdrop(colors: [role.accent]))
        .tint(role.accent)
    }
}

// MARK: - Private

private extension Screen {
    var jumpButton: some View {
        Button {
            withAnimation {
                position.scrollTo(edge: .bottom)
            }
        } label: {
            Image(systemName: "arrow.down")
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(role.accent, in: .circle)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
        .accessibilityLabel(Text(.noteJumpToLatest))
        .padding(.trailing, 20)
        .padding(.bottom, 12)
    }
}

private extension ScrollGeometry {
    // 末尾の余白に収まるずれは、末尾にいるものとみなす
    var reachesEnd: Bool {
        visibleRect.maxY >= contentSize.height + contentInsets.bottom - 36
    }
}
