//
//  HomeView.swift
//  Moist
//
//  Created by Lin Thit Khant on 30/10/2569 BE.
//


import SwiftUI
import Supabase

// MARK: - Home destination

struct HomeView: View {

    @ObservedObject var feedViewModel: FeedViewModel

    @Binding var publishedPostID: UUID?
    @Binding var menuRoute: RawdeaPostRoute?

    let pendingPublishedPostID: UUID?
    let onCreatePost: () -> Void

    @State private var currentUserId: UUID?
    @State private var viewer: Profile?

    @Environment(\.scenePhase)
    private var scenePhase

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    @Environment(\.rawdeaOpenPostRoute)
    private var openPostRoute

    @Environment(\.rawdeaOpenMenu)
    private var openMenu

    @Environment(\.accessibilityVoiceOverEnabled)
    private var voiceOverEnabled

    @AccessibilityFocusState(for: .voiceOver)
    private var isPublicationActionFocused: Bool

    var body: some View {

        FeedView(
            viewModel: feedViewModel,
            currentUserId: currentUserId,
            newlyPublishedPostID: pendingPublishedPostID ?? publishedPostID,
            onCreatePost: onCreatePost
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The compose row scrolls away with the feed.
        .environment(\.rawdeaScrollingFeedHeader, AnyView(composeRow))
        .background(
            RawdeaPalette.canvas.ignoresSafeArea()
        )
        .overlay(alignment: .bottom) {
            if let publishedPostID {
                publicationConfirmation(postID: publishedPostID)
                    .padding(.horizontal, RawdeaSpacing.screenInset)
                    .padding(.bottom, RawdeaSpacing.xs)
            }
        }
        .task(id: publishedPostID) {
            guard let publishedPostID else { return }
            AccessibilityNotification.Announcement("Post published").post()

            do {
                try await Task.sleep(for: .seconds(voiceOverEnabled ? 10 : 5))
                while isPublicationActionFocused {
                    try await Task.sleep(for: .seconds(1))
                }
                if self.publishedPostID == publishedPostID {
                    self.publishedPostID = nil
                }
            } catch {
                return
            }
        }
        .onDisappear {
            publishedPostID = nil
        }

        // No title: the header holds only the menu.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // A flat symbol, without the glass circle behind it.
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) {
                    menuButton
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    menuButton
                }
            }
        }

        .onChange(of: menuRoute) { _, route in
            guard let route else { return }
            openPostRoute?(route)
            menuRoute = nil
        }

        // MARK: - Current user

        .task {

            do {

                let user = try await SupabaseManager
                    .client
                    .auth
                    .session
                    .user

                currentUserId = user.id
                viewer = try? await ProfileService()
                    .fetchProfile(userId: user.id)

            } catch {

                currentUserId = nil

                print(
                    "Couldn't retrieve current user: \(error)"
                )
            }
        }

        // MARK: - Foreground revalidation

        .onChange(of: scenePhase) { _, phase in

            guard phase == .active else {
                return
            }

            Task {
                await feedViewModel.reloadVisiblePosts()
            }
        }
    }

    // MARK: - Menu button

    private var menuButton: some View {
        Button {
            openMenu?()
        } label: {
            // Drawn, because the system symbol's lines are longer.
            VStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().frame(width: 16, height: 2)
                }
            }
            // Leading, so the symbol lines up with the avatars.
            .frame(
                width: RawdeaSpacing.minimumTouchTarget,
                height: RawdeaSpacing.minimumTouchTarget,
                alignment: .leading
            )
            .contentShape(Rectangle())
        }
        // Toolbar items start further in than the posts.
        .padding(.leading, RawdeaSpacing.feedInset - RawdeaSpacing.screenInset)
        .accessibilityLabel("Feeds")
    }

    // MARK: - Compose row

    private var composeRow: some View {

        VStack(spacing: 0) {

            Button(action: onCreatePost) {

                HStack(alignment: .top, spacing: RawdeaSpacing.sm) {

                    RawdeaInitialAvatar(
                        name: viewer?.username ?? "?",
                        colorName: viewer?.displayname,
                        url: viewer?.avatarUrl
                    )

                    VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {

                        Text(viewer?.username ?? " ")
                            .font(RawdeaTypography.authorName)
                            .foregroundStyle(RawdeaPalette.primaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text("What's new?")
                            .font(RawdeaTypography.postBody)
                            .foregroundStyle(RawdeaPalette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, RawdeaSpacing.feedInset)
                .padding(.vertical, RawdeaSpacing.sm)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("What's new? Create a post")
            .accessibilityIdentifier("home-compose")

            Divider()
                .overlay(RawdeaPalette.divider)
        }
    }

    // MARK: - Publication confirmation

    private func publicationConfirmation(postID: UUID) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.sm))

        return layout {
            Label("Posted", systemImage: "checkmark.circle.fill")
                .font(RawdeaTypography.authorName)
                .foregroundStyle(RawdeaPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let openPostRoute,
               feedViewModel.posts.contains(where: { $0.id == postID }) {
                Button {
                    publishedPostID = nil
                    openPostRoute(.discussion(postID))
                } label: {
                    Text("View")
                        .font(RawdeaTypography.authorName)
                        .frame(
                            minWidth: RawdeaSpacing.minimumTouchTarget,
                            minHeight: RawdeaSpacing.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(RawdeaPalette.primaryText)
                .accessibilityLabel("View published post")
                .accessibilityFocused($isPublicationActionFocused)
            }
        }
        .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        .padding(.horizontal, RawdeaSpacing.md)
        .padding(.vertical, RawdeaSpacing.xxs)
        .background(RawdeaPalette.surface, in: RoundedRectangle(cornerRadius: RawdeaSpacing.lg))
        .overlay {
            RoundedRectangle(cornerRadius: RawdeaSpacing.lg)
                .strokeBorder(RawdeaPalette.activityOutline)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }
}
