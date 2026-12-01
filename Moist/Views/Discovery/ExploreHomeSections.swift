//
//  ExploreHomeSections.swift
//  Rawdea
//

import SwiftUI

/// Explore before a search: posts waiting for a reply, then
/// Projects to follow.
struct ExploreHomeSections: View {

    @ObservedObject var viewModel: ExploreHomeViewModel

    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Dark enough to read as small text on white.
    private static let noReplies = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? .systemOrange
            : UIColor(red: 0.63, green: 0.37, blue: 0, alpha: 1)
    })

    var body: some View {

        List {

            if !viewModel.hasContent {

                if let error = viewModel.errorMessage {

                    RawdeaEmptyState(
                        symbol: "exclamationmark.circle",
                        title: "Couldn't load Explore",
                        message: error,
                        actionTitle: "Retry"
                    ) {
                        Task { await viewModel.load() }
                    }
                    .exploreRow()

                } else {

                    loading("Loading Explore...")
                }

            } else {

                if let error = viewModel.errorMessage {
                    refreshError(error)
                }

                waitingSection
                projectSection
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(RawdeaPalette.canvas)
        .scrollDismissesKeyboard(.interactively)
        .rawdeaRefreshable { await viewModel.load() }
        // Runs again when Explore reappears or the stage changes.
        .task(id: viewModel.stage) { await viewModel.load() }
        .alert(
            "Couldn't update follow",
            isPresented: Binding(
                get: { viewModel.followError != nil },
                set: { if !$0 { viewModel.followError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.followError ?? "")
        }
    }

    // MARK: - Waiting for a reply

    @ViewBuilder
    private var waitingSection: some View {

        heading("Waiting for a reply", detail: "Newest")

        if viewModel.hasLoadedWaiting {

            if viewModel.waiting.isEmpty {
                note("No posts are waiting for a reply.")
            }

            ForEach(viewModel.waiting) { post in
                waitingCard(post)
                    .exploreRow()
            }
        }
    }

    private func waitingCard(_ post: Post) -> some View {

        let username = post.author?.username ?? "Unknown"
        let replies = post.replyCount == 1 ? "1 reply" : "\(post.replyCount) replies"
        let footer = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xs))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.sm))

        return VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {

            Button {
                openPostRoute?(.discussion(post.id))
            } label: {
                VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {
                    cardHeader(post, username: username)
                    Text(post.content)
                        .font(RawdeaTypography.postBody)
                        .foregroundStyle(RawdeaPalette.primaryText)
                        .lineLimit(3)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens the post")

            footer {
                Text(replies)
                    .font(RawdeaTypography.metadata.weight(post.replyCount == 0 ? .semibold : .regular))
                    .foregroundStyle(post.replyCount == 0
                        ? Self.noReplies
                        : RawdeaPalette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    openPostRoute?(.discussion(post.id))
                } label: {
                    Text("Reply")
                        .font(RawdeaTypography.metadata.weight(.semibold))
                        .foregroundStyle(RawdeaPalette.onPrimaryFill)
                        .padding(.horizontal, RawdeaSpacing.md)
                        .padding(.vertical, RawdeaSpacing.xs)
                        .background(
                            RawdeaPalette.primaryFill,
                            in: RoundedRectangle(cornerRadius: RawdeaSpacing.buttonRadius)
                        )
                        // The pill looks small but keeps a full target.
                        .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reply to \(username)")
            }
        }
        .padding(.horizontal, RawdeaSpacing.sm)
        .padding(.top, RawdeaSpacing.sm)
        .padding(.bottom, RawdeaSpacing.xxs)
        .overlay {
            RoundedRectangle(cornerRadius: RawdeaSpacing.md)
                .strokeBorder(RawdeaPalette.divider)
                .allowsHitTesting(false)
        }
    }

    private func cardHeader(_ post: Post, username: String) -> some View {

        HStack(alignment: .top, spacing: RawdeaSpacing.sm) {

            if !dynamicTypeSize.isAccessibilitySize {
                RawdeaInitialAvatar(
                    name: username,
                    colorName: post.author?.displayName,
                    url: post.author?.avatarUrl
                )
            }

            VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {

                RawdeaWrapLayout(spacing: RawdeaSpacing.xs) {
                    Text(username)
                        .font(RawdeaTypography.authorName)
                        .foregroundStyle(RawdeaPalette.primaryText)
                    Text(post.kind.title)
                        .font(RawdeaTypography.caption.weight(.semibold))
                        .foregroundStyle(RawdeaPalette.secondaryText)
                        .padding(.horizontal, RawdeaSpacing.xs)
                        .background(RawdeaPalette.surface, in: Capsule())
                }

                Text("\(Text(post.project?.name ?? "Project").bold().foregroundStyle(RawdeaPalette.link)) · \(PostRowView.shortAge(of: post.createdAt, at: .now))")
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
            }
        }
    }

    // MARK: - Projects to follow

    @ViewBuilder
    private var projectSection: some View {

        heading("Projects to follow")

        stageChips
            .exploreRow(insets: EdgeInsets())

        if !viewModel.hasLoadedProjects {

            if viewModel.errorMessage == nil {
                loading("Loading Projects...")
            }

        } else {

            if viewModel.projects.isEmpty {
                note(viewModel.stage == nil
                     ? "No new Projects to follow."
                     : "No new Projects at this stage.")
            }

            ForEach(viewModel.projects) { item in
                projectRow(item)
                    .listRowBackground(RawdeaPalette.canvas)
                    .listRowSeparatorTint(RawdeaPalette.divider)
            }
        }
    }

    private var stageChips: some View {

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: RawdeaSpacing.xs) {
                RawdeaChip(title: "All stages", isSelected: viewModel.stage == nil) {
                    viewModel.select(nil)
                }
                ForEach(ProjectStage.allCases, id: \.self) { item in
                    RawdeaChip(title: item.title, isSelected: viewModel.stage == item) {
                        viewModel.select(item)
                    }
                }
            }
            .padding(.horizontal, RawdeaSpacing.screenInset)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Project stage")
    }

    private func projectRow(_ item: ListedProject) -> some View {

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: RawdeaSpacing.sm))

        return layout {

            Button {
                openPostRoute?(.project(item.id))
            } label: {
                RawdeaProjectSummary(
                    project: item.project,
                    snippet: item.latest?.content,
                    updatedAt: item.latest?.createdAt
                )
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Project")

            RawdeaFollowButton(
                isFollowing: viewModel.followedIds.contains(item.id),
                isUpdating: viewModel.updatingId == item.id,
                isCompact: true,
                followLabel: "Follow \(item.project.name)",
                unfollowLabel: "Unfollow \(item.project.name)"
            ) {
                Task { await viewModel.toggleFollow(item.id) }
            }
        }
    }

    // MARK: - Rows

    private func refreshError(_ message: String) -> some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
            RawdeaInlineError(message: "Couldn't refresh Explore. \(message)")
            Button("Retry") {
                Task { await viewModel.load() }
            }
            .buttonStyle(.bordered)
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        }
        .exploreRow()
    }

    private func loading(_ title: String) -> some View {
        RawdeaLoadingIndicator(title)
            .frame(maxWidth: .infinity)
            .padding(.vertical, RawdeaSpacing.xl)
            .exploreRow()
    }

    private func heading(_ title: String, detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(RawdeaTypography.secondary.weight(.semibold))
                .foregroundStyle(RawdeaPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: RawdeaSpacing.xs)
            if let detail {
                Text(detail)
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
            }
        }
        .exploreRow()
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(RawdeaTypography.secondary)
            .foregroundStyle(RawdeaPalette.secondaryText)
            .padding(.vertical, RawdeaSpacing.sm)
            .exploreRow()
    }
}

private extension View {

    func exploreRow(
        insets: EdgeInsets? = nil
    ) -> some View {
        listRowInsets(insets)
            .listRowSeparator(.hidden)
            .listRowBackground(RawdeaPalette.canvas)
    }
}
