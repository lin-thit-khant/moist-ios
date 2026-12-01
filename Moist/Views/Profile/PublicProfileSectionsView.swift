//
//  PublicProfileSectionsView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 10/11/2569 BE.
//

import SwiftUI

struct PublicProfileSectionsView: View {

    let userId: UUID

    @StateObject private var postsViewModel =
        AuthorPostsViewModel()

    @StateObject private var projectsViewModel =
        ProjectsViewModel()

    private var publicPosts: [Post] {

        postsViewModel.posts.filter { !$0.isHidden }
    }

    private var projectList: ProfileProjectList {
        ProfileProjectList(
            projects: projectsViewModel.projects,
            contributed: contributed,
            isOwn: false
        )
    }

    @State private var contributed: [ContributedProject]?
    @State private var didContributionsFail = false
    @State private var hasLoaded = false
    @State private var mayHaveReplies = true

    /// Everything loaded without errors and nothing is public.
    private var hasNothingPublic: Bool {
        hasLoaded &&
        postsViewModel.errorMessage == nil &&
        projectsViewModel.errorMessage == nil &&
        publicPosts.isEmpty &&
        projectList.hasNothing &&
        !mayHaveReplies
    }

    var body: some View {

        Group {
            if hasNothingPublic {
                // One message instead of an empty Posts tab and an empty Projects tab.
                RawdeaEmptyState(
                    symbol: "doc.text",
                    title: "Nothing shared yet",
                    message: "Public posts and Projects will appear here."
                )
            } else {
                RawdeaProfileWorkSections(
                    userId: userId,
                    chips: { projectRow },
                    posts: { postsSection }
                )
            }
        }
        .task(id: userId) {

            hasLoaded = false

            await postsViewModel.loadPosts(
                userId: userId
            )

            await projectsViewModel.loadProjects(
                userId: userId
            )

            do {
                contributed = try await CollaborationService()
                    .fetchContributedTo(userId: userId)
                didContributionsFail = false
            } catch {
                didContributionsFail = true
            }

            // A failed check keeps the tabs, where it can be retried.
            let replies = try? await PostEngagementService()
                .fetchReplies(userId: userId)
            mayHaveReplies = replies?.isEmpty != true

            hasLoaded = true
        }
    }

    // MARK: - Posts

    private var postsSection: some View {

        VStack(
            alignment: .leading,
            spacing: RawdeaSpacing.md
        ) {

            if postsViewModel.isLoading &&
               postsViewModel.posts.isEmpty {

                RawdeaLoadingIndicator("Loading posts...")

            } else if let error =
                postsViewModel.errorMessage,
                postsViewModel.posts.isEmpty {

                RawdeaInlineError(
                    message: error
                )

                Button("Try Again") {

                    Task {

                        await postsViewModel.loadPosts(
                            userId: userId
                        )
                    }
                }
                .frame(
                    minHeight:
                        RawdeaSpacing.minimumTouchTarget
                )

            } else if publicPosts.isEmpty {

                Text("No public posts yet.")
                    .font(
                        RawdeaTypography.secondary
                    )
                    .foregroundStyle(
                        RawdeaPalette.secondaryText
                    )

            } else {

                LazyVStack(spacing: 0) {

                    ForEach(publicPosts) { post in

                        PostRowView(post: post, horizontalInset: 0)

                        Divider()
                            .overlay(
                                RawdeaPalette.divider
                            )
                    }
                }
            }

            if !postsViewModel.posts.isEmpty,
               let error = postsViewModel.errorMessage {

                RawdeaInlineError(
                    message:
                        "Couldn't refresh posts. \(error)"
                )

                Button("Try Again") {
                    Task { await postsViewModel.loadPosts(userId: userId) }
                }
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            }
        }
    }

    // MARK: - Public Projects

    @ViewBuilder
    private var projectRow: some View {

        if let error = projectsViewModel.errorMessage {
            RawdeaInlineError(message: error)
            Button("Try Again") {
                Task { await projectsViewModel.loadProjects(userId: userId) }
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        }

        RawdeaProfileProjectRow(
            userId: userId,
            isOwn: false,
            list: projectList,
            didContributionsFail: didContributionsFail
        )
    }
}
