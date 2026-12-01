//
//  RawdeaSideMenu.swift
//  Rawdea
//

import SwiftUI

/// Slides the menu in from the left, pushing the app aside so that
/// only its leading edge stays visible.
struct RawdeaSideMenuContainer<Content: View>: View {

    @Binding var isOpen: Bool
    let onSelect: (RawdeaPostRoute) -> Void
    @ViewBuilder let content: Content

    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How much of the app stays visible beside the menu.
    private let visibleEdge: CGFloat = 80

    private var menuWidth: CGFloat {
        max(width - visibleEdge, 0)
    }

    private var shape: some View {
        RoundedRectangle(cornerRadius: isOpen ? 40 : 0, style: .continuous)
            .ignoresSafeArea()
    }

    var body: some View {

        ZStack(alignment: .leading) {

            menu
                .frame(width: menuWidth)
                .accessibilityHidden(!isOpen)

            content
                .accessibilityHidden(isOpen)
                .mask { shape }
                .overlay {
                    if isOpen {
                        closeArea
                    }
                }
                .background {
                    shape
                        .foregroundStyle(RawdeaPalette.canvas)
                        .shadow(color: .black.opacity(isOpen ? 0.12 : 0), radius: 20)
                }
                .offset(x: isOpen ? menuWidth : 0)
        }
        .background(RawdeaPalette.canvas.ignoresSafeArea())
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: isOpen)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    // A tap or a leftward swipe on the visible edge closes the menu.
    private var closeArea: some View {

        Button {
            isOpen = false
        } label: {
            shape
                .foregroundStyle(RawdeaPalette.canvas.opacity(0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(
            DragGesture(minimumDistance: 20).onEnded { drag in
                if drag.translation.width < 0 {
                    isOpen = false
                }
            }
        )
        .accessibilityLabel("Close Feeds")
    }

    private var menu: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: RawdeaSpacing.md) {

                Text("Feeds")
                    .font(RawdeaTypography.screenTitle)
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 0) {
                    row("Saved posts", "bookmark", .savedPosts)
                    divider
                    row("Following", "person.2", .following)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: RawdeaSpacing.cardRadius)
                        .strokeBorder(RawdeaPalette.activityOutline)
                        .allowsHitTesting(false)
                }
            }
            .padding(RawdeaSpacing.screenInset)
        }
        .accessibilityAction(.escape) { isOpen = false }
    }

    private var divider: some View {
        Divider()
            .overlay(RawdeaPalette.divider)
            .padding(.leading, RawdeaSpacing.md)
    }

    private func row(
        _ title: String,
        _ symbol: String,
        _ route: RawdeaPostRoute
    ) -> some View {

        Button {
            isOpen = false
            onSelect(route)
        } label: {
            Label(title, systemImage: symbol)
                .font(RawdeaTypography.authorName)
                .foregroundStyle(RawdeaPalette.primaryText)
                .padding(RawdeaSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension EnvironmentValues {
    /// Opens the side menu. Set by RawdeaMainTabView.
    @Entry var rawdeaOpenMenu: (() -> Void)? = nil
}
