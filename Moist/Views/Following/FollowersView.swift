//
//  FollowersView.swift
//  Rawdea
//

import SwiftUI

/// People who follow an account, or the people it follows.
struct FollowersView: View {

    /// Nil for the signed-in user.
    var userId: UUID? = nil
    var showsFollowing = false

    private var title: String { showsFollowing ? "Following" : "Followers" }

    @State private var followers: [PostAuthor]?
    @State private var didFail = false

    var body: some View {

        Group {
            if didFail {
                RawdeaEmptyState(
                    symbol: "exclamationmark.circle",
                    title: "Couldn't load \(title.lowercased())",
                    message: "Check your connection and try again.",
                    actionTitle: "Try Again"
                ) {
                    Task { await load() }
                }
            } else if let followers {
                if followers.isEmpty {
                    RawdeaEmptyState(
                        symbol: "person.2",
                        title: showsFollowing ? "Not following anyone yet" : "No followers yet",
                        message: showsFollowing
                            ? "People this account follows appear here."
                            : userId == nil
                                ? "People who follow you appear here."
                                : "People who follow this account appear here."
                    )
                } else {
                    list(followers)
                }
            } else {
                RawdeaLoadingIndicator("Loading \(title.lowercased())...")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RawdeaPalette.canvas.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func list(_ people: [PostAuthor]) -> some View {

        List(people, id: \.id) { person in
            let name = person.displayName.trimmingCharacters(in: .whitespacesAndNewlines)

            NavigationLink(value: RawdeaPostRoute.author(person.id)) {
                HStack(spacing: RawdeaSpacing.sm) {
                    RawdeaInitialAvatar(name: person.username, colorName: name, url: person.avatarUrl)

                    VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
                        Text(person.username)
                            .font(RawdeaTypography.authorName)
                            .foregroundStyle(RawdeaPalette.primaryText)
                        if !name.isEmpty {
                            Text(name)
                                .font(RawdeaTypography.metadata)
                                .foregroundStyle(RawdeaPalette.secondaryText)
                        }
                    }
                }
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            }
            .listRowBackground(RawdeaPalette.canvas)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .rawdeaRefreshable { await load() }
    }

    private func load() async {
        didFail = false
        do {
            followers = try await FollowingService().fetchFollowPeople(
                userId: userId,
                following: showsFollowing
            )
        } catch is CancellationError {
            return
        } catch {
            if followers == nil { didFail = true }
        }
    }
}
