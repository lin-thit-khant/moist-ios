//
//  FeedView.swift
//  Moist
//
//  Created by Lin Thit Khant on 3/11/2569 BE.
//

import SwiftUI

struct FeedView: View {

    @ObservedObject var viewModel: FeedViewModel

    let currentUserId: UUID?
    let newlyPublishedPostID: UUID?
    let onCreatePost: () -> Void

    @State private var selectedPostForEditing: Post?
    var body: some View {
        RawdeaHomeFeedList(
            posts: viewModel.posts,
            hasLoaded: viewModel.hasLoaded,
            isLoading: viewModel.isLoading,
            hasLoadError: viewModel.errorMessage != nil,
            hasMore: viewModel.hasMore,
            isLoadingMore: viewModel.isLoadingMore,
            hasPaginationError: viewModel.paginationErrorMessage != nil,
            emptySymbol: "text.bubble",
            emptyTitle: "No posts yet",
            emptyMessage: "Share the first idea with Rawdea.",
            emptyActionTitle: "Create a post",
            emptyAction: onCreatePost,
            refresh: {
                await viewModel.refreshPosts()
            },
            loadMore: viewModel.loadMorePosts
        ) { post in
            PostRowView(
                post: post,
                currentUserId: currentUserId,
                onEdit: { selectedPostForEditing = post },
                onDelete: {
                    Task { await viewModel.deletePost(postId: post.id) }
                },
                isReader: true
            )
        }
        .onAppear {
            Task {
                await viewModel.reloadVisiblePosts(keepingPublishedPost: newlyPublishedPostID)
            }
        }
        .sheet(item: $selectedPostForEditing) { post in
            EditPostView(post: post, viewModel: viewModel)
        }
        .alert(
            "Couldn't delete post",
            isPresented: Binding(
                get: { viewModel.deletionErrorMessage != nil },
                set: { if !$0 { viewModel.clearDeletionError() } }
            )
        ) {
            Button("OK", role: .cancel) {
                viewModel.clearDeletionError()
            }
        } message: {
            Text(viewModel.deletionErrorMessage ?? "")
        }
    }
}

struct RawdeaHomeFeedList<Row: View>: View {

    let posts: [Post]
    let hasLoaded: Bool
    let isLoading: Bool
    let hasLoadError: Bool
    let hasMore: Bool
    let isLoadingMore: Bool
    let hasPaginationError: Bool
    let emptySymbol: String
    let emptyTitle: String
    let emptyMessage: String
    let emptyActionTitle: String
    let emptyAction: () -> Void
    let refresh: () async -> Void
    let loadMore: () async -> Void
    let postRow: (Post) -> Row

    @State private var showsProgress = false
    @Environment(\.rawdeaScrollingFeedHeader) private var scrollingHeader

    private var isInitialLoad: Bool {
        posts.isEmpty && !hasLoaded && !hasLoadError
    }

    var body: some View {
        List {
            if let scrollingHeader {
                scrollingHeader
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(RawdeaPalette.canvas)
            }

            if posts.isEmpty {
                emptyContent
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(RawdeaPalette.canvas)
            } else {
                if hasLoadError {
                    errorRow("Couldn't refresh posts.") {
                        await refresh()
                    }
                }

                ForEach(Array(posts.enumerated()), id: \.element.id) { index, post in
                    VStack(spacing: 0) {
                        postRow(post)

                        Divider()
                            .overlay(RawdeaPalette.divider)
                            .padding(.leading, RawdeaSpacing.feedDividerInset)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(RawdeaPalette.canvas)
                    .onAppear {
                        guard RawdeaFeedPaging.shouldLoadMore(
                            index: index,
                            count: posts.count,
                            hasMore: hasMore,
                            isLoading: isLoading,
                            isLoadingMore: isLoadingMore,
                            hasPaginationError: hasPaginationError
                        ) else { return }
                        Task { await loadMore() }
                    }
                }

                if hasPaginationError {
                    errorRow("Couldn't load more posts.") {
                        await loadMore()
                    }
                } else if hasMore {
                    loadMoreRow
                } else {
                    RawdeaFeedEnd()
                        .listRowSeparator(.hidden)
                        .listRowBackground(RawdeaPalette.canvas)
                }
            }
        }
        .listStyle(.plain)
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .background(RawdeaPalette.canvas)
        .rawdeaRefreshable { await refresh() }
        .task(id: isInitialLoad || isLoadingMore) {
            showsProgress = false
            guard isInitialLoad || isLoadingMore else { return }

            // Keep fast loads from flashing a spinner.
            do {
                try await Task.sleep(for: .milliseconds(250))
                showsProgress = true
            } catch {
                return
            }
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        if hasLoadError {
            RawdeaEmptyState(
                symbol: "exclamationmark.circle",
                title: "Couldn't load posts",
                message: "Check your connection and try again.",
                actionTitle: "Retry"
            ) {
                Task { await refresh() }
            }
            .disabled(isLoading)
        } else if isInitialLoad {
            RawdeaLoadingIndicator("Loading posts…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, RawdeaSpacing.xl)
                .opacity(showsProgress ? 1 : 0)
                .accessibilityHidden(!showsProgress)
        } else {
            RawdeaEmptyState(
                symbol: emptySymbol,
                title: emptyTitle,
                message: emptyMessage,
                actionTitle: emptyActionTitle,
                action: emptyAction
            )
        }
    }

    private var loadMoreRow: some View {
        let showsSpinner = isLoadingMore && showsProgress

        return RawdeaLoadingIndicator(size: 20)
            .opacity(showsSpinner ? 1 : 0)
            .frame(maxWidth: .infinity, minHeight: RawdeaSpacing.minimumTouchTarget)
            .accessibilityLabel("Loading more posts")
            .accessibilityHidden(!showsSpinner)
            .listRowSeparator(.hidden)
            .listRowBackground(RawdeaPalette.canvas)
            // A trigger row that appeared mid-load won't appear again.
            .task(id: [isLoading, isLoadingMore]) {
                guard !isLoading, !isLoadingMore else { return }
                // A new page pushes this row away, which cancels the wait.
                do {
                    try await Task.sleep(for: .milliseconds(150))
                } catch {
                    return
                }
                // Unstructured, so scrolling away doesn't cancel the page.
                Task { await loadMore() }
            }
    }

    private func errorRow(
        _ message: String,
        retry: @escaping () async -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
            RawdeaInlineError(message: message)

            Button {
                Task { await retry() }
            } label: {
                Text("Retry")
                    .font(RawdeaTypography.button)
                    .frame(
                        minWidth: RawdeaSpacing.minimumTouchTarget,
                        minHeight: RawdeaSpacing.minimumTouchTarget,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(RawdeaPalette.primaryText)
            .disabled(isLoading || isLoadingMore)
        }
        .padding(.vertical, RawdeaSpacing.xs)
        .listRowSeparator(.hidden)
        .listRowBackground(RawdeaPalette.canvas)
    }
}

// MARK: - Paging

enum RawdeaFeedPaging {

    /// How close to the end a post row asks for the next page.
    static let triggerDistance = 5

    static func shouldLoadMore(
        index: Int,
        count: Int,
        hasMore: Bool,
        isLoading: Bool,
        isLoadingMore: Bool,
        hasPaginationError: Bool
    ) -> Bool {
        hasMore
            && !isLoading
            && !isLoadingMore
            && !hasPaginationError
            && index >= count - triggerDistance
    }
}

// MARK: - Scrolling feed header

private struct RawdeaScrollingFeedHeaderKey: EnvironmentKey {
    static let defaultValue: AnyView? = nil
}

extension EnvironmentValues {
    /// A header the Home feed scrolls as its first row.
    var rawdeaScrollingFeedHeader: AnyView? {
        get { self[RawdeaScrollingFeedHeaderKey.self] }
        set { self[RawdeaScrollingFeedHeaderKey.self] = newValue }
    }
}

/// The calm end of a Home list.
struct RawdeaFeedEnd: View {

    var body: some View {
        VStack(spacing: RawdeaSpacing.xxs) {
            Text("That's everything so far.")
                .font(RawdeaTypography.authorName)
                .foregroundStyle(RawdeaPalette.primaryText)
            Text("More is still forming.")
                .font(RawdeaTypography.secondary)
                .foregroundStyle(RawdeaPalette.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.vertical, RawdeaSpacing.lg)
        .accessibilityElement(children: .combine)
    }
}
