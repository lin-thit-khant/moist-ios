//
//  RawdeaNotificationsViewModelTests.swift
//  Rawdea
//
//  Activity's loading, badge and read state.
//

import XCTest
@testable import Rawdea

@MainActor
final class RawdeaNotificationsViewModelTests: XCTestCase {

    private let service = FakeNotifications()
    private let held = FakeHeldPosts()

    private func makeModel() -> NotificationsViewModel {
        NotificationsViewModel(service: service, heldPostService: held)
    }

    private func item(read: Bool = false) -> RawdeaNotification {
        RawdeaNotification(
            id: UUID(), recipientId: UUID(), actorId: UUID(),
            kind: .userFollow, postId: nil, projectId: nil,
            isRead: read, createdAt: Date(), actor: nil
        )
    }

    private func notice(seen: Bool) -> HeldPostNotice {
        HeldPostNotice(
            id: UUID(), content: "post", reason: .severalLinks,
            status: .approved, appealed: false, seen: seen
        )
    }

    func testBadgeAddsUnseenHeldResultsToUnreadRows() async {
        service.items = [item(), item(read: true)]
        held.items = [notice(seen: false), notice(seen: true)]
        let model = makeModel()

        await model.refreshUnreadCount()

        XCTAssertEqual(model.unreadCount, 2)
    }

    func testAFailedCountKeepsTheLastBadge() async {
        service.items = [item()]
        let model = makeModel()
        await model.refreshUnreadCount()

        service.countFailure = Offline()
        await model.refreshUnreadCount()

        XCTAssertEqual(model.unreadCount, 1)
    }

    func testLoadingMarksHeldResultsSeen() async {
        held.items = [notice(seen: false)]
        let model = makeModel()

        await model.loadNotifications()

        XCTAssertEqual(held.seenCalls, 1)
        XCTAssertEqual(model.unreadCount, 0)
    }

    func testReloadKeepsRowsWhileFetchingAndWhenItFails() async {
        service.items = [item()]
        held.items = [notice(seen: true)]
        let model = makeModel()
        await model.loadNotifications()

        var rowsDuringFetch = 0
        service.onFetch = { rowsDuringFetch = model.notifications.count }
        service.fetchFailure = Offline()
        held.failure = Offline()
        await model.loadNotifications()

        XCTAssertEqual(rowsDuringFetch, 1)
        XCTAssertEqual(model.notifications.count, 1)
        XCTAssertEqual(model.heldNotices.count, 1)
        XCTAssertTrue(model.hasLoaded)
        XCTAssertNotNil(model.errorMessage)
    }

    func testAGroupIsReadAtOnceWithOneWrite() async {
        service.items = [item(), item(), item()]
        let model = makeModel()
        await model.loadNotifications()
        let group = Array(service.items.prefix(2).map(\.id))

        let write = model.markAsRead(group)

        // Before the write has run.
        XCTAssertEqual(model.notifications.map(\.isRead), [true, true, false])
        XCTAssertEqual(model.unreadCount, 1)
        XCTAssertTrue(service.writes.isEmpty)

        await write?.value

        XCTAssertEqual(service.writes, [group])
        XCTAssertEqual(model.unreadCount, 1)
    }

    func testReadRowsAreNotWrittenAgain() async {
        service.items = [item(read: true)]
        let model = makeModel()
        await model.loadNotifications()

        XCTAssertNil(model.markAsRead(service.items.map(\.id)))
        XCTAssertTrue(service.writes.isEmpty)
    }

    func testAReloadThatOvertakesTheWriteKeepsTheRowRead() async {
        service.items = [item()]
        let model = makeModel()
        await model.loadNotifications()
        service.appliesWrites = false

        await model.markAsRead(service.items.map(\.id))?.value
        await model.loadNotifications()

        XCTAssertEqual(model.notifications.map(\.isRead), [true])
    }

    func testAFailedWriteIsSilentAndRestoredByTheServer() async {
        service.items = [item()]
        let model = makeModel()
        await model.loadNotifications()
        service.writeFailure = Offline()

        await model.markAsRead(service.items.map(\.id))?.value

        XCTAssertNil(model.actionErrorMessage)
        XCTAssertEqual(model.unreadCount, 1)

        await model.loadNotifications()

        XCTAssertEqual(model.notifications.map(\.isRead), [false])
    }

    func testMarkAllClearsRowsAndBadge() async {
        service.items = [item(), item()]
        let model = makeModel()
        await model.loadNotifications()
        XCTAssertTrue(model.canMarkAllRead)

        await model.markAllAsRead()

        XCTAssertEqual(model.notifications.map(\.isRead), [true, true])
        XCTAssertEqual(model.unreadCount, 0)
        XCTAssertFalse(model.canMarkAllRead)
    }

    func testAFailedMarkAllChangesNothingAndSaysSo() async {
        service.items = [item()]
        let model = makeModel()
        await model.loadNotifications()
        service.writeFailure = Offline()

        await model.markAllAsRead()

        XCTAssertEqual(model.notifications.map(\.isRead), [false])
        XCTAssertEqual(model.unreadCount, 1)
        XCTAssertNotNil(model.actionErrorMessage)
    }

    func testRepliesIncludeCommentsOnAnyPost() {
        var comment = RawdeaNotification(
            id: UUID(), recipientId: UUID(), actorId: UUID(),
            kind: .postComment, postId: UUID(), projectId: nil,
            isRead: false, createdAt: Date(), actor: nil
        )
        comment.post = NotificationPost(kind: .note, content: "idea")

        XCTAssertTrue(comment.matches(.answers))
        XCTAssertEqual(
            RawdeaActivityFilter.allCases.map(\.title),
            ["All", "Replies", "Boosts", "Projects"]
        )
    }
}

private struct Offline: Error {}

@MainActor
private final class FakeNotifications: NotificationServicing {

    var items: [RawdeaNotification] = []
    var writes: [[UUID]] = []
    var fetchFailure: Error?
    var countFailure: Error?
    var writeFailure: Error?
    var appliesWrites = true
    var onFetch: () -> Void = {}

    func fetchNotifications() async throws -> [RawdeaNotification] {
        onFetch()
        if let fetchFailure { throw fetchFailure }
        return items
    }

    func fetchUnreadCount() async throws -> Int {
        if let countFailure { throw countFailure }
        return items.filter { !$0.isRead }.count
    }

    func markAsRead(notificationIds: [UUID]) async throws {
        if let writeFailure { throw writeFailure }
        writes.append(notificationIds)
        guard appliesWrites else { return }
        for index in items.indices where notificationIds.contains(items[index].id) {
            items[index].isRead = true
        }
    }

    func markAllAsRead() async throws {
        if let writeFailure { throw writeFailure }
        for index in items.indices {
            items[index].isRead = true
        }
    }
}

@MainActor
private final class FakeHeldPosts: HeldPostServicing {

    var items: [HeldPostNotice] = []
    var failure: Error?
    var seenCalls = 0

    func fetchMine() async throws -> [HeldPostNotice] {
        if let failure { throw failure }
        return items
    }

    func markSeen() async throws {
        seenCalls += 1
        for index in items.indices {
            items[index].seen = true
        }
    }

    func askForSecondLook(id: UUID) async throws {}
}
