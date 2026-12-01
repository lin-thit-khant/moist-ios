//
//  RawdeaReplyTests.swift
//  Rawdea
//

import XCTest
@testable import Rawdea

@MainActor
final class RawdeaReplyTests: XCTestCase {

    private func comment(
        _ minute: Double,
        parent: UUID? = nil
    ) -> PostComment {
        PostComment(
            id: UUID(),
            postId: UUID(),
            userId: UUID(),
            content: "x",
            createdAt: Date(timeIntervalSince1970: minute * 60),
            parentCommentId: parent
        )
    }

    func testThreadsNewestFirstWithRepliesOldestFirst() {
        let old = comment(1)
        let new = comment(2)
        let first = comment(3, parent: old.id)
        let second = comment(4, parent: old.id)

        let ordered = PostComment.threaded(
            [second, first, new, old], chosen: nil
        )

        XCTAssertEqual(ordered.map(\.id), [new.id, old.id, first.id, second.id])
    }

    func testChosenReplyBringsItsThreadToTheTop() {
        let old = comment(1)
        let new = comment(2)
        let child = comment(3, parent: old.id)

        let ordered = PostComment.threaded([child, new, old], chosen: child.id)

        XCTAssertEqual(ordered.map(\.id), [old.id, child.id, new.id])
    }

    func testReplyWithoutItsCommentStandsAlone() {
        let orphan = comment(3, parent: UUID())
        let other = comment(1)

        let ordered = PostComment.threaded([orphan, other], chosen: nil)

        XCTAssertEqual(ordered.map(\.id), [orphan.id, other.id])
    }

    func testDecodesParentComment() throws {
        let parent = UUID()
        let json = """
            {"id":"\(UUID())","post_id":"\(UUID())","user_id":"\(UUID())",
             "content":"x","created_at":0,"parent_comment_id":"\(parent)"}
            """

        let decoded = try JSONDecoder().decode(
            PostComment.self, from: Data(json.utf8)
        )

        XCTAssertEqual(decoded.parentCommentId, parent)
    }
}
