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
            .padding(.bottom, Self.bottomPadding)
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(jumpsToLatest ? .automatic : .hidden)
        .onScrollGeometryChange(for: Bool.self, of: { $0.reachesEnd(within: Self.bottomPadding) }) { _, newValue in
            isAtEnd = newValue
        }
        .overlay(alignment: .bottom) {
            ZStack {
                if jumpsToLatest, !isAtEnd {
                    jumpButton
                        .padding(.bottom, 12)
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
    nonisolated static var bottomPadding: CGFloat { 36 }

    @ViewBuilder
    var jumpButton: some View {
        let button = Button {
            withAnimation {
                position.scrollTo(edge: .bottom)
            }
        } label: {
            Label {
                Text(.noteJumpToLatest)
            } icon: {
                Image(systemName: "arrow.down")
            }
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(role.accent)
        }
        if #available(iOS 26, *) {
            button
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
        } else {
            button
                .buttonStyle(JumpButtonAppearance())
        }
    }
}

private struct JumpButtonAppearance: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(minHeight: 38)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(.black.opacity(0.06), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.1), radius: 4, y: 3)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private extension ScrollGeometry {
    func reachesEnd(within margin: CGFloat) -> Bool {
        visibleRect.maxY >= contentSize.height + contentInsets.bottom - margin
    }
}
