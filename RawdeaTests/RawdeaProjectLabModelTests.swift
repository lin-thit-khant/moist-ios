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

    func testHeadlinePrefersTheOpenQuestionOverANewerUpdate() {

        let question = post(2, kind: .question)
        let later = post(6, kind: .progress)

        let headline = ProjectTimeline.headline(posts: [later, question], cycle: 1)

        XCTAssertEqual(headline?.post.id, question.id)
        XCTAssertEqual(headline?.isOpenQuestion, true)
    }

    func testHeadlineFallsBackToTheLatestVisibleUpdate() {

        var answered = post(3, kind: .question)
        answered.bestReplyId = UUID()
        var lastCycle = post(1, kind: .question)
        lastCycle.cycle = 1
        var update = post(4, kind: .progress)
        update.cycle = 2
        var hidden = post(8)
        hidden.isHidden = true
        var ownerHidden = post(9)
        ownerHidden.ownerHidden = true
        var auto = post(7)
        auto.stageEvents = [PostStageEvent(toStage: .shipped, autoPost: true)]

        let headline = ProjectTimeline.headline(
            posts: [lastCycle, answered, update, hidden, ownerHidden, auto],
            cycle: 2
        )

        XCTAssertEqual(headline?.post.id, update.id)
        XCTAssertEqual(headline?.isOpenQuestion, false)
        XCTAssertNil(ProjectTimeline.headline(posts: [hidden, auto], cycle: 1))
    }

    func testLastUpdatedSkipsHiddenPostsAndFallsBackToTheStageDate() {

        var hidden = post(9)
        hidden.isHidden = true

        XCTAssertEqual(
            ProjectTimeline.lastUpdated(posts: [post(4), hidden], stageChangedAt: date(2)),
            date(4)
        )
        XCTAssertEqual(
            ProjectTimeline.lastUpdated(posts: [hidden], stageChangedAt: date(2)),
            date(2)
        )
    }

    func testFilterLabelNamesWhatIsNarrowed() {

        func label(_ kind: PostKind?, _ cycle: CycleChoice) -> String {
            ProjectTimeline.filterLabel(kind: kind, cycle: cycle, current: 3)
        }

        XCTAssertEqual(label(nil, .current), "Filter")
        XCTAssertEqual(label(.question, .current), PostKind.question.filterTitle)
        XCTAssertEqual(label(nil, .past(1)), "Cycle 1")
        XCTAssertEqual(label(nil, .all), "All cycles")
        XCTAssertEqual(label(.note, .all), "2 filters")
    }

    func testStatusNamesAProjectOutOfSight() {

        var lab = project(stage: .shipped, movedOn: 2)
        XCTAssertNil(lab.outOfSightTitle)

        lab.isHidden = true
        XCTAssertEqual(lab.outOfSightTitle, "Hidden")

        lab.isArchived = true
        XCTAssertEqual(lab.outOfSightTitle, "Archived")
    }
}
