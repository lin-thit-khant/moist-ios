//
//  RawdeaProjectCard.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 24/11/2569 BE.
//


import SwiftUI

/// A Project at a glance, in at most four rows so it reads in a few
/// seconds: icon, title and stage; one-line pitch; latest update;
/// owner and when it was last updated. Cards and headers use this and
/// add no more rows above the fold.
// The last row is the category tag and last update.
struct RawdeaProjectSummary: View {

    let project: Project
    var snippet: String? = nil
    var updatedAt: Date? = nil
    var owner: String? = nil
    var isHeader = false
    var onOwner: (() -> Void)? = nil
    /// A header's action, in place of the stage badge.
    var action: AnyView? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {

            titleRow

            if !project.about.isEmpty {
                Text(project.about)
                    .font(RawdeaTypography.postBody)
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .lineLimit(1)
            }

            if let snippet {
                Text(snippet)
                    .font(RawdeaTypography.secondary)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }

            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleRow: some View {

        // Large text puts the badge under the title.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xxs))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xs))

        return layout {

            if !dynamicTypeSize.isAccessibilitySize {
                RawdeaProjectAvatar(
                    name: project.name,
                    size: isHeader ? RawdeaSpacing.avatarColumn : RawdeaSpacing.xl
                )
            }

            Text(project.name)
                .font(isHeader ? .title2.weight(.bold) : .headline.weight(.bold))
                .foregroundStyle(RawdeaPalette.link)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(isHeader ? .isHeader : [])

            if project.isPinned {
                Image(systemName: "pin.fill")
                    .font(RawdeaTypography.caption)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .accessibilityLabel("Pinned")
            }

            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }

            if isHeader {
                action
            } else {
                Text(project.stage.title)
                    .font(RawdeaTypography.caption.weight(.semibold))
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, RawdeaSpacing.xs)
                    .padding(.vertical, RawdeaSpacing.xxs)
                    .background(RawdeaPalette.surface, in: Capsule())
                    .accessibilityLabel("Stage: \(project.stage.title)")
            }
        }
    }

    @ViewBuilder
    private var footer: some View {

        if project.category != nil || owner != nil || updatedAt != nil {

            RawdeaWrapLayout(spacing: RawdeaSpacing.xxs) {

                if let category = project.category {
                    Text(category.title)
                        .font(RawdeaTypography.caption.weight(.medium))
                        .foregroundStyle(RawdeaPalette.primaryText)
                        .lineLimit(1)
                        .padding(.horizontal, RawdeaSpacing.xs)
                        .overlay {
                            Capsule().strokeBorder(RawdeaPalette.divider)
                        }
                        .accessibilityLabel("Category: \(category.title)")
                }

                if let owner {
                    tappable(onOwner, hint: "Opens profile") {
                        Text(owner)
                            .fontWeight(.semibold)
                            .foregroundStyle(RawdeaPalette.primaryText)
                            .lineLimit(1)
                    }
                }

                if let updatedAt {
                    let age = PostRowView.shortAge(of: updatedAt, at: .now)
                    let text = age == "now" ? "Updated just now" : "Updated \(age) ago"
                    Text(owner == nil ? text : "· \(text)")
                        .lineLimit(1)
                }
            }
            .font(RawdeaTypography.metadata)
            .foregroundStyle(RawdeaPalette.secondaryText)
        }
    }

    @ViewBuilder
    private func tappable<Label: View>(
        _ action: (() -> Void)?,
        hint: String,
        @ViewBuilder label: () -> Label
    ) -> some View {

        if let action {
            Button(action: action) {
                label()
                    .padding(.vertical, RawdeaSpacing.xxs)
                    .contentShape(Rectangle())
                    .padding(.vertical, -RawdeaSpacing.xxs)
            }
            .buttonStyle(.plain)
            .accessibilityHint(hint)
        } else {
            label()
        }
    }
}

/// A Project in a list. It loads its own latest post.
struct RawdeaProjectCard: View {

    let project: Project

    @State private var latest: Post?

    var body: some View {

        RawdeaProjectSummary(
            project: project,
            snippet: latest?.content,
            updatedAt: latest?.createdAt ?? project.stageChangedAt
        )
        .accessibilityElement(children: .combine)
        // shortcut: one request per card. Fetch them together when
        // lists grow past a few dozen Projects.
        .task(id: project.id) {
            latest = try? await PostService()
                .fetchLatestPosts(projectId: project.id, limit: 1)
                .first
        }
    }
}
