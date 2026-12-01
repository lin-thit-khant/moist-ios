//
//  RawdeaProfileTests.swift
//  Rawdea
//

import XCTest
@testable import Rawdea

final class RawdeaProfileTests: XCTestCase {

    private func project(
        _ name: String,
        age: TimeInterval = 0,
        archived: Bool = false,
        hidden: Bool = false,
        pinned: Bool = false
    ) -> Project {
        let date = Date(timeIntervalSince1970: 1_000_000 - age)
        return Project(
            id: UUID(), userId: UUID(), name: name, createdAt: date,
            isArchived: archived, isHidden: hidden, isPinned: pinned,
            stage: .early, stageChangedAt: date, isDefault: false
        )
    }

    private let helped = ContributedProject(
        projectId: UUID(), projectName: "Helped",
        ownerUsername: "owner", isContributor: true
    )

    func testRowShowsPinnedThenNewestAndNoArchived() {
        let list = ProfileProjectList(
            projects: [
                project("Old", age: 20),
                project("Gone", archived: true, pinned: true),
                project("New", age: 10),
                project("Pinned", age: 30, pinned: true)
            ],
            contributed: [helped],
            isOwn: true
        )

        XCTAssertEqual(list.row.map(\.name), ["Pinned", "New"])
        XCTAssertEqual(list.archived.map(\.name), ["Gone"])
        // Old, the archived one and the contribution.
        XCTAssertEqual(list.moreTitle(didContributionsFail: false), "+3 Projects")
    }

    func testOthersSeeNoHiddenOrArchivedProjects() {
        let list = ProfileProjectList(
            projects: [project("Hidden", hidden: true), project("Gone", archived: true)],
            contributed: [],
            isOwn: false
        )

        XCTAssertTrue(list.row.isEmpty)
        XCTAssertTrue(list.hasNothing)
        XCTAssertNil(list.moreTitle(didContributionsFail: false))
    }

    func testContributionsAloneAreSomethingToShow() {
        let list = ProfileProjectList(projects: [], contributed: [helped], isOwn: false)

        XCTAssertFalse(list.hasNothing)
        XCTAssertEqual(list.moreTitle(didContributionsFail: false), "1 Project")
    }

    func testUnknownContributionsAreNotNothing() {
        let list = ProfileProjectList(projects: [], contributed: nil, isOwn: false)

        XCTAssertFalse(list.hasNothing)
        XCTAssertNil(list.moreTitle(didContributionsFail: false))
        XCTAssertEqual(list.moreTitle(didContributionsFail: true), "All Projects")
    }

    func testTwoProjectsNeedNoMoreChip() {
        let list = ProfileProjectList(
            projects: [project("One"), project("Two")],
            contributed: [],
            isOwn: true
        )

        XCTAssertNil(list.moreTitle(didContributionsFail: false))
    }
}
