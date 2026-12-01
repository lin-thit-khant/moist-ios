//
//  PostDetailView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 16/11/2569 BE.
//


import Supabase
import SwiftUI

struct PostDetailView: View {

    let postId: UUID

    @StateObject private var viewModel =
        PostDetailViewModel()

    @StateObject private var bookmarkViewModel =
        PostBookmarkViewModel()

    @State private var commentDraft = ""
    @State private var replyTarget: PostComment?
    @State private var viewerName: String?
    @State private var viewerDisplayName: String?
    @State private var viewerAvatarUrl: String?

    @State private var editingCommentId: UUID?
    @State private var editDraft = ""

    @State private var pendingDeletionId: UUID?
    @State private var reportTarget: ReportTarget?
    @StateObject private var ownerActions = FeedViewModel()
    @State private var postBeingEdited: Post?
    @State private var isConfirmingPostDeletion = false
    @Environment(\.dismiss) private var dismiss

    @FocusState private var isCommentFocused: Bool

    @AccessibilityFocusState
    private var focusedCommentId: UUID?

    @Environment(\.scenePhase)
    private var scenePhase

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Environment(\.rawdeaOpenPostRoute)
    private var openPostRoute

    @State private var likePop = 0

    // MARK: - Validation

    private var trimmedComment: String {
        commentDraft.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    private var trimmedEdit: String {
        editDraft.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    private var commentCharacterCount: Int {

        RawdeaTextLength.count(commentDraft)
    }

    private var editCharacterCount: Int {

        RawdeaTextLength.count(editDraft)
    }
    
    private var canSendComment: Bool {

        !trimmedComment.isEmpty &&
        commentCharacterCount <= 500 &&
        !viewModel.isSubmittingComment &&
        !viewModel.isLoading
    }

    // MARK: - Body

    var body: some View {

        Group {

            if let post = viewModel.post {

                ScrollViewReader { proxy in

                    // A question has its answer field in the page.
                    discussionList(post: post, scrollProxy: proxy)
                        .safeAreaInset(
                            edge: .bottom,
                            spacing: 0
                        ) {

                            commentComposer(
                                scrollProxy: proxy
                            )
                        }
                }

            } else if let error = viewModel.errorMessage {

                VStack(spacing: RawdeaSpacing.md) {

                    RawdeaEmptyState(
                        symbol:
                            "exclamationmark.circle",
                        title: "Post Unavailable",
                        message: error,
                        actionTitle: "Try Again"
                    ) {

                        Task {
                            await viewModel.loadPost(
                                postId: postId
                            )
                        }
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity
                )

            } else {

                RawdeaLoadingIndicator("Loading discussion...")
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
            }
        }
        .background(
            RawdeaPalette.canvas.ignoresSafeArea()
        )
        .navigationTitle(viewModel.post?.kind == .question ? "Question" : "Discussion")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.comments.map(\.id)) {
            await viewModel.loadCommentLikes()
        }
        .task {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                return
            }
            let profile = try? await ProfileService()
                .fetchProfile(userId: user.id)
            viewerName = profile?.username
            viewerDisplayName = profile?.displayname
            viewerAvatarUrl = profile?.avatarUrl
        }
        .toolbar {
            if let post = viewModel.post,
               viewModel.viewerId == post.userId {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit Post", systemImage: "pencil") {
                            postBeingEdited = post
                        }
                        Button("Delete Post", systemImage: "trash", role: .destructive) {
                            isConfirmingPostDeletion = true
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .disabled(ownerActions.deletingPostId != nil)
                    .accessibilityLabel("Post options")
                }
            }

            if let post = viewModel.post,
               post.kind == .question,
               let viewerId = viewModel.viewerId,
               viewerId != post.userId {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if viewerId == post.project?.userId {
                            Button(
                                post.ownerHidden == true
                                    ? "Show in Project"
                                    : "Hide from Project",
                                systemImage: "eye.slash"
                            ) {
                                Task {
                                    try? await CollaborationService()
                                        .setOwnerHidden(
                                            postId: post.id,
                                            hidden: post.ownerHidden != true
                                        )
                                    await viewModel.loadPost(postId: postId)
                                }
                            }
                        }
                        Button("Report Post", systemImage: "flag") {
                            reportTarget = .post(post.id)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Post options")
                }
            }
        }

        // MARK: - Initial loading

        .task(id: postId) {

            await viewModel.loadPost(
                postId: postId
            )
        }

        .task(id: postId) {

            await bookmarkViewModel.load(
                postId: postId
            )
        }

        // Recheck privacy after returning from
        // a child destination such as a profile.
        .onAppear {

            guard viewModel.post != nil else {
                return
            }

            Task {

                await viewModel.loadPost(
                    postId: postId
                )

                await bookmarkViewModel.load(
                    postId: postId
                )
            }
        }

        .onChange(of: scenePhase) { _, phase in

            guard phase == .active else {
                return
            }

            Task {

                await viewModel.loadPost(
                    postId: postId
                )

                await bookmarkViewModel.load(
                    postId: postId
                )
            }
        }

        // MARK: - Own post

        .sheet(item: $postBeingEdited, onDismiss: {
            Task { await viewModel.loadPost(postId: postId) }
        }) { post in
            EditPostView(post: post, viewModel: ownerActions)
        }
        .confirmationDialog(
            "Delete this post?",
            isPresented: $isConfirmingPostDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Post", role: .destructive) {
                Task {
                    await ownerActions.deletePost(postId: postId)
                    if ownerActions.deletionErrorMessage == nil {
                        dismiss()
                    }
                }
            }
        } message: {
            Text("This cannot be undone.")
        }
        .alert(
            "Couldn't delete post",
            isPresented: Binding(
                get: { ownerActions.deletionErrorMessage != nil },
                set: { if !$0 { ownerActions.clearDeletionError() } }
            )
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(ownerActions.deletionErrorMessage ?? "")
        }

        // MARK: - Reporting

        .sheet(item: $reportTarget) { target in

            ReportContentView(target: target)
        }

        // MARK: - Delete comment confirmation

        .confirmationDialog(
            "Delete this comment?",
            isPresented: Binding(
                get: {
                    pendingDeletionId != nil
                },
                set: { presented in

                    if !presented {
                        pendingDeletionId = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {

            Button(
                "Delete Comment",
                role: .destructive
            ) {

                guard let commentId =
                    pendingDeletionId else {
                    return
                }

                pendingDeletionId = nil

                Task {

                    await viewModel.deleteComment(
                        commentId: commentId
                    )

                    if replyTarget?.id == commentId ||
                        replyTarget?.parentCommentId == commentId {
                        replyTarget = nil
                    }
                }
            }

            Button("Cancel", role: .cancel) {
                pendingDeletionId = nil
            }
        }
    }

    // MARK: - Discussion list

    private func discussionList(
        post: Post,
        scrollProxy: ScrollViewProxy
    ) -> some View {

        List {

            // The original post and actions
            // form one continuous reading area.
            VStack(spacing: 0) {

                if post.kind == .question {

                    questionHeader(post)

                } else {

                    PostRowView(
                        post: post,
                        currentUserId: viewModel.viewerId,
                        showsDiscussionLink: false
                    )
                }

                discussionActions

                if let bookmarkError =
                    bookmarkViewModel.errorMessage {

                    VStack(
                        alignment: .leading,
                        spacing: RawdeaSpacing.xs
                    ) {

                        RawdeaInlineError(
                            message: bookmarkError
                        )

                        Button("Retry bookmark status") {

                            Task {

                                await bookmarkViewModel.load(
                                    postId: postId
                                )
                            }
                        }
                        .font(RawdeaTypography.metadata)
                        .frame(
                            minHeight:
                                RawdeaSpacing.minimumTouchTarget
                        )
                    }
                    .padding(.horizontal, RawdeaSpacing.md)
                    .padding(.bottom, RawdeaSpacing.sm)
                }

                Divider()
                    .overlay(RawdeaPalette.divider)
                    .padding(.horizontal, RawdeaSpacing.md)
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(RawdeaPalette.canvas)
            .id("original-post")

            Text(post.kind == .question ? "Answers" : "Comments")
                .font(RawdeaTypography.sectionTitle)
                .foregroundStyle(
                    RawdeaPalette.primaryText
                )
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, RawdeaSpacing.xs)
                .listRowSeparator(.hidden)
                .listRowBackground(RawdeaPalette.canvas)

            if viewModel.comments.isEmpty {

                emptyReplies(post)
                    .listRowSeparator(.hidden)
                    .listRowBackground(RawdeaPalette.canvas)

            } else {

                let ordered = viewModel.orderedComments
                // The comment after each one, for the thread line.
                let following = Dictionary(
                    uniqueKeysWithValues: zip(
                        ordered.map(\.id), ordered.dropFirst()
                    )
                )
                let loaded = Set(ordered.map(\.id))

                ForEach(ordered) { comment in

                    commentRow(
                        comment,
                        next: following[comment.id],
                        isReply: comment.parentCommentId
                            .map(loaded.contains) ?? false
                    )
                        .id(comment.id)
                        .listRowInsets(
                            EdgeInsets(
                                top: 0,
                                leading:
                                    RawdeaSpacing.feedInset,
                                bottom: 0,
                                trailing:
                                    RawdeaSpacing.feedInset
                            )
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            RawdeaPalette.canvas
                        )
                }
            }

            // MARK: - Pagination error

            if let error =
                viewModel.commentsPaginationErrorMessage {

                VStack(
                    alignment: .leading,
                    spacing: RawdeaSpacing.xs
                ) {

                    RawdeaInlineError(
                        message: "Couldn't load more comments. \(error)"
                    )

                    Button("Retry loading comments") {

                        Task {

                            await viewModel.loadMoreComments(
                                postId: postId
                            )
                        }
                    }
                    .frame(
                        minHeight:
                            RawdeaSpacing.minimumTouchTarget
                    )
                }
                .padding(.vertical, RawdeaSpacing.sm)
                .listRowSeparator(.hidden)
                .listRowBackground(RawdeaPalette.canvas)
            }

            // MARK: - Load more

            if viewModel.hasMoreComments {

                HStack {

                    Spacer(minLength: 0)

                    if viewModel.isLoadingMoreComments {

                        RawdeaLoadingIndicator(
                            "Loading more comments..."
                        )

                    } else {

                        Button("Load More Comments") {

                            Task {

                                await viewModel.loadMoreComments(
                                    postId: postId
                                )
                            }
                        }
                        .buttonStyle(.bordered)
                        .frame(
                            minHeight:
                                RawdeaSpacing.minimumTouchTarget
                        )
                    }

                    Spacer(minLength: 0)
                }
                .padding(.vertical, RawdeaSpacing.sm)
                .listRowSeparator(.hidden)
                .listRowBackground(RawdeaPalette.canvas)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(RawdeaPalette.canvas)
        .scrollDismissesKeyboard(.interactively)

        // Preserve existing privacy revalidation
        // when the user refreshes Discussion.
        .rawdeaRefreshable {

            // Loading removes this List, which would cancel
            // the refresh and leave the spinner forever. An
            // unstructured task is allowed to finish.
            await Task {

                await viewModel.loadPost(
                    postId: postId
                )

                await bookmarkViewModel.load(
                    postId: postId
                )
            }.value
        }
    }

    // MARK: - Quiet Like / Comment / Save actions

    private var discussionActions: some View {

        HStack(spacing: RawdeaSpacing.xl) {

            Button {

                Task {

                    let wasLiked = viewModel.isLiked

                    await viewModel.toggleLike(
                        postId: postId
                    )

                    // Celebrate only a like the server accepted.
                    if !wasLiked,
                       viewModel.isLiked,
                       viewModel.actionErrorMessage == nil {
                        likePop += 1
                    }
                }

            } label: {

                HStack(spacing: RawdeaSpacing.xxs) {

                    // Stays in place while loading so the
                    // like spring has a view to animate.
                    RawdeaLikeSymbol(
                        isLiked: viewModel.isLiked,
                        pop: likePop
                    )
                    .opacity(viewModel.isUpdatingLike ? 0 : 1)
                    .animation(
                        reduceMotion && viewModel.isLiked
                        && !viewModel.isUpdatingLike
                        ? .easeInOut(duration: 0.2) : nil,
                        value: viewModel.isUpdatingLike
                    )
                    // An overlay, so the spinner never widens the row.
                    .overlay {
                        if viewModel.isUpdatingLike {
                            ProgressView()
                                .accessibilityHidden(true)
                        }
                    }

                    // Zero shows nothing and takes no space.
                    if viewModel.likeCount > 0 {
                        Text(viewModel.likeCount.formatted())
                            .font(
                                RawdeaTypography.metadata
                            )
                            .foregroundStyle(
                                RawdeaPalette.primaryText
                            )
                            .rawdeaLikeCount(
                                viewModel.likeCount,
                                isLiked: viewModel.isLiked
                            )
                    }
                }
                .rawdeaActionTarget()
            }
            .buttonStyle(RawdeaLikeButtonStyle())
            .disabled(
                viewModel.isUpdatingLike ||
                viewModel.isLoading
            )
            .accessibilityLabel(
                viewModel.isLiked
                ? "Remove boost"
                : "Boost post"
            )
            .accessibilityValue(
                viewModel.likeCount == 1
                ? "1 boost"
                : "\(viewModel.likeCount) boosts"
            )
            .accessibilityAddTraits(
                viewModel.isLiked ? .isSelected : []
            )
            .sensoryFeedback(.impact(weight: .light), trigger: likePop)

            Button {

                isCommentFocused = true

            } label: {

                Image(systemName: "bubble")
                    .font(.body)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(
                        RawdeaPalette.primaryText
                    )
                    .rawdeaActionTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.post?.kind == .question ? "Add an answer" : "Write a comment")

            Button {

                Task {

                    await bookmarkViewModel
                        .toggleBookmark(
                            postId: postId
                        )
                }

            } label: {

                Group {

                    if bookmarkViewModel.isUpdating ||
                       bookmarkViewModel.isLoading {

                        ProgressView()
                            .accessibilityHidden(true)

                    } else {

                        Image(
                            systemName:
                                bookmarkViewModel.isBookmarked
                                ? "bookmark.fill"
                                : "bookmark"
                        )
                        .font(.body)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .foregroundStyle(RawdeaPalette.primaryText)
                    }
                }
                .rawdeaActionTarget()
            }
            .buttonStyle(.plain)
            .disabled(
                !bookmarkViewModel.hasLoaded ||
                bookmarkViewModel.isUpdating ||
                bookmarkViewModel.isLoading
            )
            .accessibilityLabel(
                bookmarkViewModel.isBookmarked
                ? "Remove saved post"
                : "Save post"
            )
            .accessibilityAddTraits(
                bookmarkViewModel.isBookmarked
                ? .isSelected : []
            )

            Spacer(minLength: 0)
        }
        // Line the first symbol up with the post text.
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.bottom, RawdeaSpacing.xxs)
    }

    // MARK: - Bottom-anchored comment composer

    private var isQuestion: Bool {
        viewModel.post?.kind == .question
    }

    private func commentComposer(
        scrollProxy: ScrollViewProxy
    ) -> some View {

        VStack(
            alignment: .leading,
            spacing: RawdeaSpacing.xs
        ) {

            if let error = viewModel.actionErrorMessage {

                RawdeaInlineError(message: error)
            }

            // The reply row takes the ask's place.
            if let post = viewModel.post, post.kind == .question,
               replyTarget == nil {
                askCard(post)
            }

            if let target = replyTarget {
                replyingRow(target)
            }

            if commentDraft.isEmpty {
                starterChips
            }

            HStack(
                alignment: .bottom,
                spacing: RawdeaSpacing.xs
            ) {

                if isQuestion {
                    RawdeaInitialAvatar(
                        name: viewerName ?? "?",
                        colorName: viewerDisplayName,
                        size: RawdeaSpacing.xl,
                        url: viewerAvatarUrl
                    )
                    .frame(height: RawdeaSpacing.minimumTouchTarget)
                }

                TextField(
                    composerPrompt,
                    text: $commentDraft,
                    axis: .vertical
                )
                .lineLimit(1...5)
                .focused($isCommentFocused)
                .disabled(
                    viewModel.isSubmittingComment
                )
                .font(RawdeaTypography.body)
                .foregroundStyle(
                    RawdeaPalette.primaryText
                )
                .padding(.horizontal, RawdeaSpacing.sm)
                .padding(.vertical, RawdeaSpacing.xs)
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .background(
                    RawdeaPalette.surface,
                    in: RoundedRectangle(
                        cornerRadius:
                            RawdeaSpacing.lg
                    )
                )
                // The padding around the text focuses it too.
                .contentShape(Rectangle())
                .onTapGesture {
                    isCommentFocused = true
                }
                .accessibilityLabel("Comment")
                .accessibilityHint(
                    "Write up to 500 characters"
                )

                // A question's row is quiet until something is typed.
                if !isQuestion || !commentDraft.isEmpty {

                Button {

                    Task {

                        await sendComment(
                            scrollProxy: scrollProxy
                        )
                    }

                } label: {

                    Group {

                        if viewModel.isSubmittingComment {

                            ProgressView()
                                .accessibilityHidden(true)

                        } else {

                            Image(
                                systemName: "arrow.up"
                            )
                            .font(
                                .system(
                                    .body,
                                    weight: .semibold
                                )
                            )
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .accessibilityHidden(true)
                        }
                    }
                    .frame(
                        width:
                            RawdeaSpacing.minimumTouchTarget,
                        height:
                            RawdeaSpacing.minimumTouchTarget
                    )
                    .foregroundStyle(
                        canSendComment
                        ? RawdeaPalette.onPrimaryFill
                        : RawdeaPalette.secondaryText
                    )
                    .background(
                        canSendComment
                        ? RawdeaPalette.primaryFill
                        : RawdeaPalette.divider,
                        in: Circle()
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSendComment)
                .accessibilityLabel(
                    viewModel.isSubmittingComment
                    ? "Sending comment"
                    : "Send comment"
                )
                }
            }

            RawdeaCharacterLimitText(
                count: commentCharacterCount,
                limit: 500,
                threshold: 50
            )
        }
        .padding(.horizontal, RawdeaSpacing.screenInset)
        .padding(.top, RawdeaSpacing.sm)
        .padding(.bottom, RawdeaSpacing.xs)
        .background {

            RawdeaPalette.canvas
                .ignoresSafeArea(
                    edges: .bottom
                )
        }
        .overlay(alignment: .top) {

            Rectangle()
                .fill(RawdeaPalette.divider)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
        // Keep the comment being answered above the keyboard.
        .task(id: replyTarget?.id) {
            guard let id = replyTarget?.id else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                scrollProxy.scrollTo(id, anchor: .center)
            }
        }
        .onChange(of: commentDraft) { _, _ in

            if viewModel.actionErrorMessage != nil {
                viewModel.clearActionError()
            }
        }
    }

    // MARK: - Send comment

    @MainActor
    private func sendComment(
        scrollProxy: ScrollViewProxy
    ) async {

        guard canSendComment else {
            return
        }

        let submittedText = commentDraft

        // A reply to a reply joins the same thread.
        let parentId = replyTarget.map { $0.parentCommentId ?? $0.id }

        let success = await viewModel.addComment(
            postId: postId,
            content: submittedText,
            parentCommentId: parentId
        )

        guard success else {
            // Important: preserve the draft.
            return
        }

        // The backend confirmed the new comment.
        commentDraft = ""
        replyTarget = nil

        // Approved keyboard behavior.
        isCommentFocused = false

        guard let newestId =
            viewModel.comments.first?.id else {
            return
        }

        // Let SwiftUI insert the new row before
        // requesting its scroll position.
        await Task.yield()

        if reduceMotion {

            scrollProxy.scrollTo(
                newestId,
                anchor: .center
            )

        } else {

            withAnimation(.easeOut(duration: 0.2)) {

                scrollProxy.scrollTo(
                    newestId,
                    anchor: .center
                )
            }
        }

        // Move screen-reader focus to the
        // new comment's content.
        focusedCommentId = newestId
    }

    // MARK: - Comment row

    // Comments hang from one line, like replies in a thread.
    private func commentRow(
        _ comment: PostComment,
        next: PostComment?,
        isReply: Bool
    ) -> some View {

        let usesColumn = !dynamicTypeSize.isAccessibilitySize
        let continuesThread = usesColumn && next?.parentCommentId != nil &&
            next?.parentCommentId == (comment.parentCommentId ?? comment.id)

        return VStack(
            alignment: .leading,
            spacing: RawdeaSpacing.xxs
        ) {

            HStack(
                alignment: .top,
                spacing: RawdeaSpacing.sm
            ) {

                // A second way into the profile with a full-size
                // target. A tap gesture keeps it out of VoiceOver.
                RawdeaInitialAvatar(
                    name: commentAuthorName(comment),
                    colorName: comment.author?.displayName,
                    size: RawdeaSpacing.avatarColumn,
                    url: comment.author?.avatarUrl
                )
                .frame(
                    width: RawdeaSpacing.minimumTouchTarget,
                    height: RawdeaSpacing.minimumTouchTarget
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    openPostRoute?(.author(comment.userId))
                }
                .padding(-(RawdeaSpacing.minimumTouchTarget - RawdeaSpacing.avatarColumn) / 2)
                .accessibilityHidden(true)

                VStack(
                    alignment: .leading,
                    spacing: RawdeaSpacing.xxs
                ) {

                    commentHeader(comment)

                    if usesColumn {
                        commentBody(comment)
                    }
                }
            }

            // Large text needs the width beside the avatar too.
            if !usesColumn {
                commentBody(comment)
            }

            commentActions(comment)
                .padding(.leading, usesColumn
                    ? RawdeaSpacing.avatarColumn + RawdeaSpacing.sm
                    : 0)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: RawdeaSpacing.avatarColumn,
            alignment: .topLeading
        )
        .padding(.vertical, RawdeaSpacing.sm)
        .overlay(alignment: .topLeading) {

            if continuesThread {

                Rectangle()
                    .fill(RawdeaPalette.activityOutline)
                    .frame(width: 2)
                    .padding(
                        .top,
                        RawdeaSpacing.sm + RawdeaSpacing.avatarColumn + RawdeaSpacing.xxs
                    )
                    .padding(.leading, RawdeaSpacing.avatarColumn / 2 - 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, isReply
            ? (usesColumn
                ? RawdeaSpacing.avatarColumn + RawdeaSpacing.sm
                : RawdeaSpacing.lg)
            : 0)
    }

    // MARK: - Question

    private func questionHeader(_ post: Post) -> some View {

        let name = post.project?.name ?? "Project"
        let author = post.author?.username ?? "unknown"
        let date = post.createdAt.formatted(.dateTime.day().month(.abbreviated))

        return VStack(alignment: .leading, spacing: RawdeaSpacing.sm) {

            Button {
                if let projectId = post.projectId {
                    openPostRoute?(.project(projectId))
                }
            } label: {
                HStack(spacing: RawdeaSpacing.sm) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        RawdeaInitialAvatar(
                            name: author,
                            colorName: post.author?.displayName,
                            url: post.author?.avatarUrl
                        )
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(author) \(Text(Image(systemName: "chevron.right")).font(RawdeaTypography.headerChevron).baselineOffset(RawdeaTypography.headerChevronLift).foregroundStyle(RawdeaPalette.secondaryText)) \(Text(name).font(RawdeaTypography.projectName).foregroundStyle(RawdeaPalette.link))  \(Text(date).font(RawdeaTypography.secondary).foregroundStyle(RawdeaPalette.tertiaryText))")
                            .accessibilityLabel("\(author), \(name), \(date)")
                            .font(RawdeaTypography.authorName)
                            .foregroundStyle(RawdeaPalette.primaryText)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Project")

            Text(post.content)
                .font(.body)
                .foregroundStyle(RawdeaPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.sm)
        .padding(.bottom, RawdeaSpacing.sm)
    }

    // MARK: - Composer helpers

    private var composerPrompt: String {
        if let replyTarget {
            return "Reply to \(commentAuthorName(replyTarget))..."
        }
        guard let post = viewModel.post, post.kind == .question else {
            return "Write a reply..."
        }
        guard viewModel.viewerId != post.userId,
              let author = post.author?.username else {
            return "Add an answer..."
        }
        return "Answer \(author)'s ask..."
    }

    /// The Question itself, kept beside the composer.
    // shortcut: only Questions carry an ask; other kinds need a
    // stored ask before they can show one.
    private func askCard(_ post: Post) -> some View {

        let state = viewModel.shownBestReplyId == nil ? "Open" : "Answered"
        let count = viewModel.totalReplyCount
        let counted = count == 1 ? "1 reply" : "\(count) replies"

        return VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
            Text("The ask · \(state) · \(counted)")
                .font(RawdeaTypography.metadata.weight(.semibold))
                .foregroundStyle(RawdeaPalette.secondaryText)
            Text(post.content)
                .font(RawdeaTypography.secondary)
                .foregroundStyle(RawdeaPalette.primaryText)
                .lineLimit(isCommentFocused ? 1 : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RawdeaSpacing.sm)
        .overlay {
            RoundedRectangle(cornerRadius: RawdeaSpacing.cardRadius)
                .strokeBorder(RawdeaPalette.activityOutline)
        }
        .accessibilityElement(children: .combine)
    }

    private func replyingRow(_ target: PostComment) -> some View {

        HStack(spacing: RawdeaSpacing.xs) {
            Text("Replying to \(commentAuthorName(target))")
                .font(RawdeaTypography.metadata)
                .foregroundStyle(RawdeaPalette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                replyTarget = nil
            } label: {
                Image(systemName: "xmark")
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .frame(
                        width: RawdeaSpacing.minimumTouchTarget,
                        height: RawdeaSpacing.minimumTouchTarget
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel reply to \(commentAuthorName(target))")
        }
    }

    /// One tap past the blank field.
    private var starterChips: some View {

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: RawdeaSpacing.xs) {
                ForEach(
                    isQuestion
                        ? ["In my experience", "I would", "It depends on"]
                        : ["Nice work", "Quick question:", "Same here"],
                    id: \.self
                ) { starter in
                    RawdeaChip(title: starter, isSelected: false) {
                        commentDraft = starter + " "
                        isCommentFocused = true
                    }
                    .accessibilityHint("Starts your reply")
                }
            }
        }
        .disabled(viewModel.isSubmittingComment)
    }

    private func emptyReplies(_ post: Post) -> some View {

        let isAuthor = viewModel.viewerId == post.userId

        return VStack(spacing: RawdeaSpacing.xxs) {
            Text(post.kind == .question ? "No answers yet" : "No replies yet")
                .font(RawdeaTypography.authorName)
                .foregroundStyle(RawdeaPalette.primaryText)
            Text(isAuthor
                 ? "Replies will show here."
                 : "Be first. A short reply is enough.")
                .font(RawdeaTypography.secondary)
                .foregroundStyle(RawdeaPalette.secondaryText)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, RawdeaSpacing.lg)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Comment actions

    /// The author marks one reply. On a Question the Project
    /// owner can too.
    private func canChooseReply(_ post: Post) -> Bool {
        guard let viewerId = viewModel.viewerId else { return false }
        return viewerId == post.userId ||
            (post.kind == .question && viewerId == post.project?.userId)
    }

    @ViewBuilder
    private func commentActions(_ comment: PostComment) -> some View {

        if let post = viewModel.post, editingCommentId != comment.id {

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: RawdeaSpacing.sm))

            layout {

                if post.kind == .question {
                    answerLikeButton(comment)
                }

                Button {
                    replyTarget = comment
                    isCommentFocused = true
                } label: {
                    Text("Reply")
                        .font(RawdeaTypography.metadata.weight(.semibold))
                        .foregroundStyle(RawdeaPalette.secondaryText)
                        .frame(
                            minWidth: RawdeaSpacing.minimumTouchTarget,
                            minHeight: RawdeaSpacing.minimumTouchTarget,
                            alignment: .leading
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reply to \(commentAuthorName(comment))")

                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }

                // Thanking yourself means nothing outside a Question.
                if canChooseReply(post),
                   viewModel.shownBestReplyId == nil,
                   post.kind == .question || comment.userId != viewModel.viewerId {
                    chooseReplyButton(comment, isQuestion: post.kind == .question)
                }
            }
        }
    }

    private func chooseReplyButton(
        _ comment: PostComment,
        isQuestion: Bool
    ) -> some View {

        Button {
            Task {
                await viewModel.chooseBestReply(comment.id)
            }
        } label: {
            Text(isQuestion ? "Mark as best" : "Mark helpful")
                .font(RawdeaTypography.metadata.weight(.semibold))
                .foregroundStyle(isQuestion
                    ? RawdeaPalette.onAccent
                    : RawdeaPalette.primaryText)
                .padding(.horizontal, RawdeaSpacing.sm)
                .padding(.vertical, RawdeaSpacing.xs)
                .background(
                    isQuestion ? RawdeaPalette.accent : RawdeaPalette.surface,
                    in: RoundedRectangle(cornerRadius: RawdeaSpacing.xs)
                )
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isChoosingBestReply)
    }

    private func answerLikeButton(_ comment: PostComment) -> some View {

        let isLiked = viewModel.likedCommentIds.contains(comment.id)

        return Button {
            Task { await viewModel.toggleCommentLike(comment.id) }
        } label: {
            HStack(spacing: RawdeaSpacing.xxs) {
                if viewModel.likingCommentId == comment.id {
                    ProgressView()
                } else {
                    Image(systemName: isLiked ? "arrowshape.up.fill" : "arrowshape.up")
                }
                if comment.likeCount > 0 {
                    Text(comment.likeCount.formatted())
                        .font(RawdeaTypography.metadata)
                }
            }
            .foregroundStyle(isLiked
                ? RawdeaPalette.activityRed
                : RawdeaPalette.primaryText)
            .frame(
                minWidth: RawdeaSpacing.minimumTouchTarget,
                minHeight: RawdeaSpacing.minimumTouchTarget,
                alignment: .leading
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.likingCommentId != nil)
        .accessibilityLabel(isLiked ? "Remove boost from answer" : "Boost answer")
        .accessibilityValue(comment.likeCount == 1 ? "1 boost" : "\(comment.likeCount) boosts")
    }

    // The author can undo their choice from the answer's menu.
    @ViewBuilder
    private func removeChoiceButton(_ comment: PostComment) -> some View {

        if let post = viewModel.post,
           post.bestReplyId == comment.id,
           canChooseReply(post) {

            Button(
                post.kind == .question
                    ? "Remove best answer"
                    : "Remove helpful mark",
                systemImage: "xmark.circle"
            ) {
                Task { await viewModel.chooseBestReply(nil) }
            }
        }
    }

    private func commentHeader(
        _ comment: PostComment
    ) -> some View {

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: RawdeaSpacing.xs))

        return HStack(alignment: .top, spacing: RawdeaSpacing.xs) {

            authorControl(comment.userId) {

                layout {

                    Text(commentAuthorName(comment))
                        .font(RawdeaTypography.authorName)
                        .foregroundStyle(RawdeaPalette.primaryText)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(PostRowView.shortAge(of: comment.createdAt, at: context.date))
                            .font(RawdeaTypography.metadata)
                            .foregroundStyle(RawdeaPalette.secondaryText)
                            .lineLimit(1)
                    }
                    .layoutPriority(1)
                }
                .padding(.top, RawdeaSpacing.sm)
                .contentShape(Rectangle())
                .padding(.top, -RawdeaSpacing.sm)
            }
            .accessibilityLabel(
                "View profile for \(commentAuthorName(comment))"
            )
            .accessibilityValue(Text(comment.createdAt, style: .relative))
            .frame(maxWidth: .infinity, alignment: .leading)

            if viewModel.post?.bestReplyId == comment.id {
                Text("\(Image(systemName: "checkmark")) \(isQuestion ? "Best answer" : "Helpful")")
                    .font(RawdeaTypography.metadata.weight(.semibold))
                    .foregroundStyle(RawdeaPalette.primaryText)
            }

            if let viewerId = viewModel.viewerId {

                // Keeps a 44 pt target without making
                // the name row taller.
                Group {

                    if viewerId == comment.userId {

                        ownCommentMenu(comment)

                    } else {

                        reportCommentMenu(comment)
                    }
                }
                .padding(.vertical, -RawdeaSpacing.sm)
                .padding(.trailing, -RawdeaSpacing.sm)
            }
        }
    }

    // A button rather than a List link, which would add a chevron
    // and make the whole row open the profile.
    @ViewBuilder
    private func authorControl<LabelContent: View>(
        _ userId: UUID,
        @ViewBuilder label: () -> LabelContent
    ) -> some View {

        if let openPostRoute {

            Button {
                openPostRoute(.author(userId))
            } label: {
                label()
            }
            .buttonStyle(.plain)

        } else {

            NavigationLink(value: RawdeaPostRoute.author(userId)) {
                label()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func commentBody(
        _ comment: PostComment
    ) -> some View {

        // MARK: Inline editing

        if editingCommentId == comment.id {

            TextField(
                "Edit comment",
                text: $editDraft,
                axis: .vertical
            )
            .lineLimit(2...5)
            .font(RawdeaTypography.body)
            .padding(RawdeaSpacing.xs)
            .background(
                RawdeaPalette.surface,
                in: RoundedRectangle(cornerRadius: RawdeaSpacing.xs)
            )
            .disabled(
                viewModel.isEditingComment
            )

            HStack(spacing: RawdeaSpacing.sm) {

                Button("Cancel") {
                    editingCommentId = nil
                    editDraft = ""
                }
                .buttonStyle(.borderless)
                .disabled(
                    viewModel.isEditingComment
                )

                Spacer(minLength: 0)

                RawdeaCharacterLimitText(
                    count: editCharacterCount,
                    limit: 500,
                    threshold: 50
                )

                Button("Save") {

                    Task {

                        let success =
                            await viewModel.editComment(
                                commentId: comment.id,
                                content: editDraft
                            )

                        if success {
                            editingCommentId = nil
                            editDraft = ""
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    trimmedEdit.isEmpty ||
                    editCharacterCount > 500 ||
                    trimmedEdit == comment.content ||
                    viewModel.isEditingComment
                )
            }

        } else {

            Text(comment.content)
                .font(RawdeaTypography.postBody)
                .foregroundStyle(
                    RawdeaPalette.primaryText
                )
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
                .accessibilityFocused(
                    $focusedCommentId,
                    equals: comment.id
                )
        }
    }

    // MARK: - Author name

    private func commentAuthorName(
        _ comment: PostComment
    ) -> String {

        comment.author?.username ?? "unknown"
    }

    // MARK: - Own comment options

    private func ownCommentMenu(
        _ comment: PostComment
    ) -> some View {

        Menu {

            removeChoiceButton(comment)

            Button {

                editingCommentId = comment.id
                editDraft = comment.content

            } label: {

                Label(
                    "Edit Comment",
                    systemImage: "pencil"
                )
            }

            Button(role: .destructive) {

                pendingDeletionId = comment.id

            } label: {

                Label(
                    "Delete Comment",
                    systemImage: "trash"
                )
            }

        } label: {

            commentOptionsIcon
        }
        .disabled(
            viewModel.isEditingComment ||
            viewModel.isDeletingComment
        )
        .accessibilityLabel("Comment options")
    }

    // MARK: - Report comment

    private func reportCommentMenu(
        _ comment: PostComment
    ) -> some View {

        Menu {

            removeChoiceButton(comment)

            Button {

                reportTarget = .comment(
                    comment.id
                )

            } label: {

                Label(
                    "Report Comment",
                    systemImage: "flag"
                )
            }

        } label: {

            commentOptionsIcon
        }
        .accessibilityLabel("Comment options")
    }

    private var commentOptionsIcon: some View {

        Image(systemName: "ellipsis")
            .font(.body)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(
                RawdeaPalette.secondaryText
            )
            .frame(
                width: RawdeaSpacing.minimumTouchTarget,
                height: RawdeaSpacing.minimumTouchTarget
            )
            .contentShape(Rectangle())
    }
}
