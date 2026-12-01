//
//  ExploreHomeViewModel.swift
//  Rawdea
//

import Combine
import Foundation

/// Explore before a search: posts waiting for a reply and
/// Projects to follow.
@MainActor
final class ExploreHomeViewModel: ObservableObject {

    @Published private(set) var waiting: [Post] = []
    @Published private(set) var projects: [ListedProject] = []
    @Published private(set) var followedIds: Set<UUID> = []
    @Published private(set) var updatingId: UUID?
    @Published private(set) var hasLoadedWaiting = false
    @Published private(set) var hasLoadedProjects = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var stage: ProjectStage?
    @Published var followError: String?

    static let loadFailure = "Check your connection and try again."

    private let source: ExploreHomeLoading
    private let setFollowing: (UUID, Bool) async throws -> Void
    private var requestID = UUID()

    init(
        source: ExploreHomeLoading = DiscoveryService(),
        setFollowing: @escaping (UUID, Bool) async throws -> Void = { id, follow in
            if follow {
                try await FollowingService().followProject(projectId: id)
            } else {
                try await FollowingService().unfollowProject(projectId: id)
            }
        }
    ) {
        self.source = source
        self.setFollowing = setFollowing
    }

    var hasContent: Bool { hasLoadedWaiting || hasLoadedProjects }

    /// Projects loaded for another stage are not kept.
    func select(_ newStage: ProjectStage?) {

        guard newStage != stage else { return }

        // A load already running is for the old stage.
        requestID = UUID()
        stage = newStage
        projects = []
        followedIds = []
        hasLoadedProjects = false
        errorMessage = nil
    }

    /// Both sections load at once. One that fails keeps what it
    /// showed before.
    func load() async {

        let ticket = UUID()
        requestID = ticket
        let stage = stage

        async let waitingResult = result {
            try await self.source.fetchWaitingPosts(limit: 5)
        }
        async let projectsResult = result {
            try await self.source.fetchActiveProjects(stage: stage, limit: 10)
        }

        let (newWaiting, newProjects) = await (waitingResult, projectsResult)

        guard requestID == ticket, !Task.isCancelled else { return }

        var failed = false

        switch newWaiting {
        case .success(let posts):
            waiting = posts
            hasLoadedWaiting = true
        case .failure:
            failed = true
        }

        switch newProjects {
        case .success(let items):
            projects = items
            // The list holds only Projects not yet followed.
            followedIds = []
            hasLoadedProjects = true
        case .failure:
            failed = true
        }

        errorMessage = failed ? Self.loadFailure : nil
    }

    func toggleFollow(_ projectId: UUID) async {

        guard updatingId == nil else { return }

        updatingId = projectId
        defer { updatingId = nil }

        let follow = !followedIds.contains(projectId)

        do {
            try await setFollowing(projectId, follow)
            // A load still running may not know about this change.
            requestID = UUID()
            if follow {
                followedIds.insert(projectId)
            } else {
                followedIds.remove(projectId)
            }
        } catch {
            followError = "Couldn't update that follow. Try again."
        }
    }

    private func result<Value>(
        _ work: () async throws -> Value
    ) async -> Result<Value, Error> {
        do {
            return .success(try await work())
        } catch {
            return .failure(error)
        }
    }
}
