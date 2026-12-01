//
//  RawdeaUserFollowSection.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 24/11/2569 BE.
//


import SwiftUI

struct RawdeaUserFollowSection: View {

    let userId: UUID

    @ObservedObject var viewModel:
        UserFollowViewModel

    let isInteractionBlocked: Bool

    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute

    var body: some View {

        VStack(
            alignment: .leading,
            spacing: RawdeaSpacing.md
        ) {

            if viewModel.isLoading &&
               !viewModel.hasLoaded {

                RawdeaLoadingIndicator("Loading follows...")
                    .frame(
                        maxWidth: .infinity,
                        alignment: .center
                    )

            } else if viewModel.hasLoaded {

                counts

                if !viewModel.isOwnProfile {
                    followButton
                }
            }

            if let error = viewModel.errorMessage {

                RawdeaInlineError(
                    message: error
                )

                if !viewModel.hasLoaded {

                    Button("Retry Follow Status") {

                        Task {

                            await viewModel.load(
                                userId: userId
                            )
                        }
                    }
                    .frame(
                        minHeight:
                            RawdeaSpacing.minimumTouchTarget
                    )
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
    }

    private var counts: some View {
        RawdeaFollowCounts(
            followers: viewModel.followerCount,
            following: viewModel.followingCount,
            followersHint: "Opens their followers",
            followingHint: "Opens people they follow",
            openFollowers: { openPostRoute?(.userFollowers(userId)) },
            openFollowing: { openPostRoute?(.userFollowing(userId)) }
        )
    }

    private var followButton: some View {
        RawdeaFollowButton(
            isFollowing: viewModel.isFollowing,
            isUpdating: viewModel.isUpdating,
            isBlocked: isInteractionBlocked,
            isWide: true,
            followLabel: "Follow account",
            unfollowLabel: "Unfollow account"
        ) {
            Task { await viewModel.toggleFollow(userId: userId) }
        }
        .accessibilityIdentifier("profile-follow-action")
    }
}

/// "128 followers · 34 following", each count opening its list.
struct RawdeaFollowCounts: View {

    let followers: Int
    let following: Int
    let followersHint: String
    let followingHint: String
    let openFollowers: () -> Void
    let openFollowing: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xxs))

        layout {
            count(followers, followers == 1 ? "follower" : "followers", followersHint, openFollowers)
            if !isLarge {
                Text("·")
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .accessibilityHidden(true)
            }
            count(following, "following", followingHint, openFollowing)
        }
        .font(RawdeaTypography.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func count(
        _ count: Int,
        _ label: String,
        _ hint: String,
        _ action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text("\(Text(count.formatted()).fontWeight(.semibold).foregroundStyle(RawdeaPalette.primaryText)) \(label)")
                .foregroundStyle(RawdeaPalette.secondaryText)
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }
}
