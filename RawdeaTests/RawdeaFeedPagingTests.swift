import Combine
import SwiftUI
import XCTest
@testable import Rawdea

final class RawdeaFeedPagingTests: XCTestCase {

    private func shouldLoad(
        _ index: Int,
        of count: Int,
        hasMore: Bool = true,
        isLoading: Bool = false,
        isLoadingMore: Bool = false,
        hasPaginationError: Bool = false
    ) -> Bool {
        RawdeaFeedPaging.shouldLoadMore(
            index: index,
            count: count,
            hasMore: hasMore,
            isLoading: isLoading,
            isLoadingMore: isLoadingMore,
            hasPaginationError: hasPaginationError
        )
    }

    func testTriggersFromFifthFromLastRow() {
        XCTAssertEqual((0..<20).filter { shouldLoad($0, of: 20) }, Array(15..<20))
    }

    func testShortPageTriggersOnEveryRow() {
        XCTAssertTrue(shouldLoad(0, of: 3))
    }

    func testNeverTriggersWhenBlocked() {
        XCTAssertFalse(shouldLoad(15, of: 20, hasMore: false))
        XCTAssertFalse(shouldLoad(15, of: 20, isLoading: true))
        XCTAssertFalse(shouldLoad(15, of: 20, isLoadingMore: true))
        XCTAssertFalse(shouldLoad(15, of: 20, hasPaginationError: true))
    }

    func testFiresOncePerPageWhileScrolling() {
        var count = 20
        var isLoadingMore = false
        var requests = 0

        for index in 0..<40 {
            // The page lands two rows after it was requested.
            if isLoadingMore, index == 17 {
                count = 40
                isLoadingMore = false
            }
            if shouldLoad(index, of: count, isLoadingMore: isLoadingMore) {
                isLoadingMore = true
                requests += 1
            }
        }

        // One for each of the two page ends.
        XCTAssertEqual(requests, 2)
    }

    /// The row trigger and the spinner row are both on screen here.
    /// Only one of them may load, and only once.
    @MainActor
    func testShortPageLoadsExactlyOnePage() async throws {
        let model = ShortFeed()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ShortFeedView(model: model))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // Wait for the page, then leave time for an extra request.
        for _ in 0..<100 where model.posts.count < 22 {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .seconds(1))

        XCTAssertEqual(model.requests, 1)
        XCTAssertEqual(model.posts.count, 22)
    }
}

@MainActor
private final class ShortFeed: ObservableObject {

    @Published var posts = ShortFeed.page(2)
    @Published var isLoadingMore = false
    var requests = 0

    static func page(_ count: Int) -> [Post] {
        (0..<count).map { _ in
            Post(id: UUID(), userId: UUID(), content: "p", createdAt: .now)
        }
    }

    func loadMore() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        requests += 1
        defer { isLoadingMore = false }
        try? await Task.sleep(for: .milliseconds(400))
        posts += Self.page(20)
    }
}

private struct ShortFeedView: View {

    @ObservedObject var model: ShortFeed

    var body: some View {
        RawdeaHomeFeedList(
            posts: model.posts,
            hasLoaded: true,
            isLoading: false,
            hasLoadError: false,
            hasMore: true,
            isLoadingMore: model.isLoadingMore,
            hasPaginationError: false,
            emptySymbol: "text.bubble",
            emptyTitle: "",
            emptyMessage: "",
            emptyActionTitle: "",
            emptyAction: {},
            refresh: {},
            loadMore: model.loadMore
        ) { _ in
            Color.clear.frame(height: 100)
        }
    }
}
