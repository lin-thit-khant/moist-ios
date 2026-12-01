//
//  RawdeaExploreTests.swift
//  Rawdea
//
//  Explore's view models, against a stand-in backend.
//

import XCTest
@testable import Rawdea

private struct Offline: Error {}

private final class FakeExplore: ExploreHomeLoading, DiscoverySearching {

    var waiting: Result<[Post], Error> = .success([])
    var projects: Result<[ListedProject], Error> = .success([])
    var search: Result<[ListedProject], Error> = .success([])
    private(set) var stages: [ProjectStage?] = []
    var beforeReturning: (() async -> Void)?

    func fetchWaitingPosts(limit: Int) async throws -> [Post] {
        try waiting.get()
    }

    func fetchActiveProjects(stage: ProjectStage?, limit: Int) async throws -> [ListedProject] {
        stages.append(stage)
        await beforeReturning?()
        return try projects.get()
    }

    func searchPeople(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<Profile> {
        DiscoveryPage(items: [], consumedCount: 0, hasMore: false)
    }

    func searchProjects(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<ListedProject> {
        let items = try search.get()
        return DiscoveryPage(items: items, consumedCount: items.count, hasMore: false)
    }

    func searchPosts(term: String, offset: Int, limit: Int) async throws -> DiscoveryPage<Post> {
        DiscoveryPage(items: [], consumedCount: 0, hasMore: false)
    }
}

@MainActor
final class RawdeaExploreTests: XCTestCase {

    func testFailedSectionKeepsWhatItShowed() async {

        let source = FakeExplore()
        source.waiting = .success([makePost("First")])
        source.projects = .success([makeProject("Kept")])
        let model = ExploreHomeViewModel(source: source)

        await model.load()
        XCTAssertNil(model.errorMessage)

        source.waiting = .success([makePost("Second")])
        source.projects = .failure(Offline())
        await model.load()

        XCTAssertEqual(model.waiting.map(\.content), ["Second"])
        XCTAssertEqual(model.projects.map(\.project.name), ["Kept"])
        XCTAssertEqual(model.errorMessage, ExploreHomeViewModel.loadFailure)

        source.projects = .success([])
        await model.load()

        XCTAssertTrue(model.projects.isEmpty)
        XCTAssertNil(model.errorMessage)
    }

    func testFirstLoadFailureShowsOnlyThePlainMessage() async {

        let source = FakeExplore()
        source.waiting = .failure(Offline())
        source.projects = .failure(Offline())
        let model = ExploreHomeViewModel(source: source)

        await model.load()

        XCTAssertFalse(model.hasContent)
        XCTAssertEqual(model.errorMessage, ExploreHomeViewModel.loadFailure)
    }

    func testChangingStageDropsTheOtherStagesProjects() async {

        let source = FakeExplore()
        source.projects = .success([makeProject("Early one")])
        let model = ExploreHomeViewModel(source: source)

        await model.load()
        model.select(.shipped)

        XCTAssertTrue(model.projects.isEmpty)
        XCTAssertFalse(model.hasLoadedProjects)
        XCTAssertNil(model.errorMessage)

        await model.load()

        XCTAssertEqual(model.stage, .shipped)
        XCTAssertEqual(source.stages, [nil, .shipped])
    }

    func testFollowDuringALoadIsNotUndoneByIt() async {

        let source = FakeExplore()
        source.projects = .success([makeProject("Followed")])
        let model = ExploreHomeViewModel(source: source) { _, _ in }
        await model.load()
        let id = model.projects[0].id

        // The reload was sent before the follow was saved.
        source.projects = .success([])
        source.beforeReturning = { await model.toggleFollow(id) }
        await model.load()

        XCTAssertEqual(model.followedIds, [id])
        XCTAssertEqual(model.projects.map(\.id), [id])
    }

    func testFollowTogglesAndKeepsStateWhenItFails() async {

        var fails = false
        var sent: [Bool] = []
        let model = ExploreHomeViewModel(source: FakeExplore()) { _, follow in
            if fails { throw Offline() }
            sent.append(follow)
        }
        let id = UUID()

        await model.toggleFollow(id)
        XCTAssertEqual(model.followedIds, [id])

        fails = true
        await model.toggleFollow(id)
        XCTAssertEqual(model.followedIds, [id])
        XCTAssertNotNil(model.followError)

        fails = false
        await model.toggleFollow(id)
        XCTAssertTrue(model.followedIds.isEmpty)
        XCTAssertEqual(sent, [true, false])
    }

    func testSearchFailureHidesTheRawError() async {

        let source = FakeExplore()
        source.search = .failure(Offline())
        let model = DiscoveryViewModel(service: source)

        await model.search(query: "lab", category: .projects)

        XCTAssertEqual(model.errorMessage, DiscoveryViewModel.searchFailure)

        source.search = .success([makeProject("Lab")])
        await model.search(query: "lab", category: .projects)

        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.projects.map(\.project.name), ["Lab"])
    }

    func testListedProjectDecodesWithAndWithoutAPost() throws {

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        func decode(_ latest: String) throws -> ListedProject {
            try decoder.decode(ListedProject.self, from: Data("""
                {"id":"\(UUID())","user_id":"\(UUID())","name":"Lab",
                 "created_at":"2026-12-01T00:00:00Z","is_archived":false,
                 "is_hidden":false,"is_pinned":false,"stage":"early",
                 "stage_changed_at":"2026-12-01T00:00:00Z",
                 "is_default":false,"description":"","latest":\(latest)}
                """.utf8))
        }

        XCTAssertNil(try decode("[]").latest)
        XCTAssertEqual(
            try decode(#"[{"content":"Hi","created_at":"2026-12-01T00:00:00Z"}]"#)
                .latest?.content,
            "Hi"
        )
    }

    private func makePost(_ content: String) -> Post {
        Post(id: UUID(), userId: UUID(), content: content, createdAt: .now)
    }

    private func makeProject(_ name: String) -> ListedProject {
        ListedProject(project: Project(
            id: UUID(), userId: UUID(), name: name, createdAt: .now,
            isArchived: false, isHidden: false, isPinned: false,
            stage: .early, stageChangedAt: .now, isDefault: false
        ))
    }
}
