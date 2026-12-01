//
//  RawdeaProjectCard.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 24/11/2569 BE.
//


import SwiftUI

/// A Project at a glance, in at most four rows so it reads in a few
/// seconds: icon, title and stage; one-line pitch; latest update or
/// open question; category and last update. Cards and headers use this
/// and add no more rows above the fold.
struct RawdeaProjectSummary: View {

    let project: Project
    var snippet: String? = nil
    var updatedAt: Date? = nil
    var isHeader = false
    /// A header's third row, which opens its post.
    var headline: ProjectTimeline.Headline? = nil
    var onHeadline: ((Post) -> Void)? = nil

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

            if let headline {
                headlineBlock(headline)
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

            // Stacked, so the name keeps its width.
            VStack(
                alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing,
                spacing: RawdeaSpacing.xxs
            ) {

                badge(project.stage.title, label: "Stage")

                // The page also says when a Project is out of sight.
                if isHeader, let title = project.outOfSightTitle {
                    badge(title, label: "Status")
                }
            }
        }
    }

    private func badge(_ title: String, label: String) -> some View {

        Text(title)
            .font(RawdeaTypography.caption.weight(.semibold))
            .foregroundStyle(RawdeaPalette.primaryText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, RawdeaSpacing.xs)
            .padding(.vertical, RawdeaSpacing.xxs)
            .background(RawdeaPalette.surface, in: Capsule())
            .accessibilityLabel("\(label): \(title)")
    }

    private func headlineBlock(_ headline: ProjectTimeline.Headline) -> some View {

        let post = headline.post
        let answers = post.replyCount == 1 ? "1 answer" : "\(post.replyCount) answers"
        let age = PostRowView.shortAge(of: post.createdAt, at: .now)
        let label = headline.isOpenQuestion
            ? "Open question · \(answers)"
            : age == "now" ? "Latest · just now" : "Latest · \(age) ago"

        return Button {
            onHeadline?(post)
        } label: {
            VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
                Text(label)
                    .font(RawdeaTypography.metadata.weight(.semibold))
                    .foregroundStyle(RawdeaPalette.secondaryText)
                Text(post.content)
                    .font(RawdeaTypography.secondary)
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(RawdeaSpacing.sm)
            .background(
                RawdeaPalette.surface,
                in: RoundedRectangle(cornerRadius: RawdeaSpacing.cardRadius)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(headline.isOpenQuestion ? "Opens the question" : "Opens the post")
        .accessibilityIdentifier("project-headline")
    }

    @ViewBuilder
    private var footer: some View {

        if project.category != nil || updatedAt != nil {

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

                if let updatedAt {
                    let age = PostRowView.shortAge(of: updatedAt, at: .now)
                    Text(age == "now" ? "Updated just now" : "Updated \(age) ago")
                        .lineLimit(1)
                }
            }
            .font(RawdeaTypography.metadata)
            .foregroundStyle(RawdeaPalette.secondaryText)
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
