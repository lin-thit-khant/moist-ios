//
//  DiscoveryService.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 16/11/2569 BE.
//


import Foundation
import Supabase

// MARK: - Search Result Page

struct DiscoveryPage<Item> {

    let items: [Item]
    let consumedCount: Int
    let hasMore: Bool
}

/// A Project in Explore with its newest visible post, if any.
struct ListedProject: Identifiable, Decodable {

    struct Update: Decodable {
        let content: String
        let createdAt: Date

        enum CodingKeys: String, CodingKey {
            case content
            case createdAt = "created_at"
        }
    }

    let project: Project
    let latest: Update?

    var id: UUID { project.id }

    private enum CodingKeys: String, CodingKey {
        case latest
    }

    init(project: Project, latest: Update? = nil) {
        self.project = project
        self.latest = latest
    }

    init(from decoder: Decoder) throws {
        project = try Project(from: decoder)
        latest = try decoder.container(keyedBy: CodingKeys.self)
            .decode([Update].self, forKey: .latest)
            .first
    }
}

/// What search needs from the backend.
protocol DiscoverySearching {
    func searchPeople(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<Profile>
    func searchProjects(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<ListedProject>
    func searchPosts(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<Post>
}

/// What Explore shows before a search.
protocol ExploreHomeLoading {
    func fetchWaitingPosts(limit: Int) async throws -> [Post]
    func fetchActiveProjects(stage: ProjectStage?, limit: Int) async throws -> [ListedProject]
}

// MARK: - Service

struct DiscoveryService: DiscoverySearching, ExploreHomeLoading {

    private let client: SupabaseClient
    private let postService: PostService

    init(
        client: SupabaseClient = SupabaseManager.client
    ) {
        self.client = client
        self.postService = PostService(client: client)
    }

    // MARK: - Explore

    func fetchWaitingPosts(
        limit: Int = 5
    ) async throws -> [Post] {

        let records: [DiscoveryIDRecord] = try await client
            .rpc(
                "rawdea_posts_waiting_for_reply",
                params: ["page_size": limit]
            )
            .execute()
            .value

        let ids = records.map(\.id)
        let posts = try await postService.fetchPosts(postIds: ids)
        let byID = Dictionary(uniqueKeysWithValues: posts.map { ($0.id, $0) })

        return ids.compactMap { byID[$0] }
    }

    func fetchActiveProjects(
        stage: ProjectStage?,
        limit: Int = 10
    ) async throws -> [ListedProject] {

        let records: [DiscoveryIDRecord] = try await client
            .rpc(
                "rawdea_active_projects",
                params: ActiveProjectParameters(
                    stageFilter: stage?.rawValue,
                    pageSize: limit
                )
            )
            .execute()
            .value

        return try await fetchListedProjects(ids: records.map(\.id))
    }

    /// Projects in the given order, each with its newest visible
    /// post, in one request.
    private func fetchListedProjects(
        ids: [UUID]
    ) async throws -> [ListedProject] {

        guard !ids.isEmpty else { return [] }

        let projects: [ListedProject] = try await client
            .from("projects")
            .select("*, latest: posts!posts_project_owner_fk(content, created_at)")
            .in("id", values: ids.map(\.uuidString))
            .eq("is_hidden", value: false)
            .eq("is_archived", value: false)
            .eq("latest.is_hidden", value: false)
            .eq("latest.owner_hidden", value: false)
            .order("created_at", ascending: false, referencedTable: "latest")
            .limit(1, referencedTable: "latest")
            .execute()
            .value

        let byID = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })

        return ids.compactMap { byID[$0] }
    }

    // MARK: - Search People

    func searchPeople(
        term: String,
        offset: Int,
        limit: Int = 20
    ) async throws -> DiscoveryPage<Profile> {

        let page = try await fetchIDs(
            function: "rawdea_search_people",
            term: term,
            offset: offset,
            limit: limit
        )

        guard !page.ids.isEmpty else {
            return DiscoveryPage(
                items: [],
                consumedCount: 0,
                hasMore: false
            )
        }

        let profiles: [Profile] = try await client
            .from("profiles")
            .select()
            .in(
                "id",
                values: page.ids.map(\.uuidString)
            )
            .execute()
            .value

        try Task.checkCancellation()

        let byID = Dictionary(
            uniqueKeysWithValues: profiles.map {
                ($0.id, $0)
            }
        )

        let ordered = page.ids.compactMap {
            byID[$0]
        }

        return DiscoveryPage(
            items: ordered,
            consumedCount: page.ids.count,
            hasMore: page.hasMore
        )
    }

    // MARK: - Search Projects

    func searchProjects(
        term: String,
        offset: Int,
        limit: Int = 20
    ) async throws -> DiscoveryPage<ListedProject> {

        let page = try await fetchIDs(
            function: "rawdea_search_projects",
            term: term,
            offset: offset,
            limit: limit
        )

        guard !page.ids.isEmpty else {
            return DiscoveryPage(
                items: [],
                consumedCount: 0,
                hasMore: false
            )
        }

        let projects = try await fetchListedProjects(ids: page.ids)

        try Task.checkCancellation()

        return DiscoveryPage(
            items: projects,
            consumedCount: page.ids.count,
            hasMore: page.hasMore
        )
    }

    // MARK: - Search Posts

    func searchPosts(
        term: String,
        offset: Int,
        limit: Int = 20
    ) async throws -> DiscoveryPage<Post> {

        let page = try await fetchIDs(
            function: "rawdea_search_posts",
            term: term,
            offset: offset,
            limit: limit
        )

        guard !page.ids.isEmpty else {
            return DiscoveryPage(
                items: [],
                consumedCount: 0,
                hasMore: false
            )
        }

        // Reuse the existing PostService.
        // Its queries already include author
        // and Project information.

        let posts = try await postService.fetchPosts(
            postIds: page.ids
        )

        try Task.checkCancellation()

        let byID = Dictionary(
            uniqueKeysWithValues: posts.map {
                ($0.id, $0)
            }
        )

        let ordered = page.ids.compactMap {
            byID[$0]
        }
        .filter { !$0.isHidden }

        return DiscoveryPage(
            items: ordered,
            consumedCount: page.ids.count,
            hasMore: page.hasMore
        )
    }

    // MARK: - Private ID Search

    private func fetchIDs(
        function: String,
        term: String,
        offset: Int,
        limit: Int
    ) async throws -> DiscoveryIDPage {

        let safeLimit = min(max(limit, 1), 49)

        let parameters = DiscoverySearchParameters(
            searchTerm: term,
            pageSize: safeLimit + 1,
            pageOffset: max(offset, 0)
        )

        let records: [DiscoveryIDRecord] = try await client
            .rpc(
                function,
                params: parameters
            )
            .execute()
            .value

        try Task.checkCancellation()

        return DiscoveryIDPage(
            ids: Array(
                records.prefix(safeLimit).map(\.id)
            ),
            hasMore: records.count > safeLimit
        )
    }
}

// MARK: - Internal RPC Models

private struct DiscoveryIDRecord: Decodable {
    let id: UUID
}

private struct DiscoveryIDPage {
    let ids: [UUID]
    let hasMore: Bool
}

private struct ActiveProjectParameters: Encodable {

    let stageFilter: String?
    let pageSize: Int

    enum CodingKeys: String, CodingKey {
        case stageFilter = "stage_filter"
        case pageSize = "page_size"
    }
}

private struct DiscoverySearchParameters: Encodable {

    let searchTerm: String
    let pageSize: Int
    let pageOffset: Int

    enum CodingKeys: String, CodingKey {
        case searchTerm = "search_term"
        case pageSize = "page_size"
        case pageOffset = "page_offset"
    }
}
