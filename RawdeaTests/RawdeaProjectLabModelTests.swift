//
//  RawdeaProjectLabModelTests.swift
//  Rawdea
//

import XCTest
@testable import Rawdea

@MainActor
final class RawdeaProjectLabModelTests: XCTestCase {

    private let projectId = UUID()

    private func date(_ day: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(day * 86_400))
    }

    private func post(_ day: Int, kind: PostKind = .note) -> Post {
        Post(
            id: UUID(), userId: UUID(), content: "Day \(day)",
            createdAt: date(day), kind: kind
        )
    }

    private func project(stage: ProjectStage, movedOn day: Int) -> Project {
        Project(
            id: projectId, userId: UUID(), name: "Lab", createdAt: date(1),
            isArchived: false, isHidden: false, isPinned: false,
            stage: stage, stageChangedAt: date(day), isDefault: false
        )
    }

    func testAnnouncingPostBelongsToTheNewStage() {

        let old = post(2)
        let announcement = post(4, kind: .progress)
        let later = post(6)
        let event = ProjectStageEvent(
            id: UUID(), projectId: projectId, fromStage: .early,
            toStage: .inProgress, postId: announcement.id,
            createdAt: date(5)
        )

        let groups = ProjectTimeline.groups(
            posts: [later, announcement, old],
            events: [event],
            currentStage: .inProgress
        )

        XCTAssertEqual(groups.map(\.stage), [.inProgress, .early])
        XCTAssertEqual(
            groups.first?.items.map(\.id),
            [later.id, announcement.id, event.id]
        )
        XCTAssertEqual(groups.last?.items.map(\.id), [old.id])
    }

    func testTimelineWithoutHistoryIsOneGroup() {

        let groups = ProjectTimeline.groups(
            posts: [post(3), post(2)], events: [], currentStage: .shipped
        )

        XCTAssertEqual(groups.map(\.stage), [.shipped])
        XCTAssertTrue(
            ProjectTimeline.groups(posts: [], events: [], currentStage: .early)
                .isEmpty
        )
    }

    func testLikesOnOnePostShareARow() {

        let post = UUID()
        func like(_ postId: UUID, day: Int) -> RawdeaNotification {
            RawdeaNotification(
                id: UUID(), recipientId: UUID(), actorId: UUID(),
                kind: .postLike, postId: postId, projectId: nil,
                isRead: false, createdAt: date(day), actor: nil
            )
        }

        let groups = RawdeaActivityGroup.grouping(
            [like(post, day: 3), like(UUID(), day: 2), like(post, day: 1)]
        )

        XCTAssertEqual(groups.map(\.notifications.count), [2, 1])
        XCTAssertEqual(groups.first?.subject, "Someone and 1 other")
    }

    func testAChangesOwnPostIsNotListedTwice() {

        var auto = post(3)
        auto.stageEvents = [PostStageEvent(toStage: .shipped, autoPost: true)]

        let groups = ProjectTimeline.groups(
            posts: [auto, post(2)], events: [], currentStage: .shipped
        )

        XCTAssertEqual(groups.flatMap(\.items).count, 1)
        XCTAssertEqual(auto.stageEvent?.marker, "Moved to Shipped")
    }
}
