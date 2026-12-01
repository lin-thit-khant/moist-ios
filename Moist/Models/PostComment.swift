//
//  PostComment.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 16/11/2569 BE.
//

import Foundation

struct PostComment: Identifiable, Decodable {

    let id: UUID
    let postId: UUID
    let userId: UUID

    var content: String

    let createdAt: Date

    var author: PostAuthor?
    var likes: [PostCount]? = nil

    /// The top-level comment this one replies to.
    var parentCommentId: UUID? = nil

    var likeCount: Int { likes?.first?.count ?? 0 }

    enum CodingKeys: String, CodingKey {
        case id
        case postId = "post_id"
        case userId = "user_id"
        case content
        case createdAt = "created_at"
        case author
        case likes
        case parentCommentId = "parent_comment_id"
    }

    /// Threads newest first, replies under their comment oldest
    /// first. The thread holding the chosen reply leads. A reply
    /// whose comment is not here, for example after a block,
    /// stands on its own.
    static func threaded(
        _ comments: [PostComment],
        chosen: UUID?
    ) -> [PostComment] {

        let loaded = Set(comments.map(\.id))

        func root(_ comment: PostComment) -> UUID {
            guard let parent = comment.parentCommentId,
                  loaded.contains(parent) else { return comment.id }
            return parent
        }

        let threads = Dictionary(grouping: comments, by: root)
        let chosenRoot = comments.first { $0.id == chosen }.map(root)

        let roots = comments
            .filter { root($0) == $0.id }
            .sorted {
                if ($0.id == chosenRoot) != ($1.id == chosenRoot) {
                    return $0.id == chosenRoot
                }
                return $0.createdAt > $1.createdAt
            }

        return roots.flatMap { top in
            [top] + (threads[top.id] ?? [])
                .filter { $0.id != top.id }
                .sorted { $0.createdAt < $1.createdAt }
        }
    }
}

/// A person's comment, with the post it answers.
struct ProfileReply: Identifiable, Decodable {

    struct Original: Decodable {
        let content: String
    }

    let id: UUID
    let postId: UUID
    let content: String
    let createdAt: Date
    let post: Original

    enum CodingKeys: String, CodingKey {
        case id
        case postId = "post_id"
        case content
        case createdAt = "created_at"
        case post
    }
}
