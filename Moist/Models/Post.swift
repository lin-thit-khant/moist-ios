//
//  Post.swift
//  Moist
//
//  Created by Lin Thit Khant on 2/11/2569 BE.
//

import Foundation

enum PostKind: String, Codable, CaseIterable {
    case note
    case question
    case progress
    case decision
    
    var title: String {
        rawValue.capitalized
    }
}

struct Post: Identifiable, Codable {
    
    let id: UUID
    let userId: UUID
    var content: String
    let createdAt: Date
    var author: PostAuthor?
    var projectId: UUID? = nil
    var project: PostProject? = nil
    var isHidden: Bool = false
    var kind: PostKind = .note
    var bestReplyId: UUID? = nil
    /// Set when the post began as an approved suggestion.
    var suggestionId: UUID? = nil
    /// Set when the Project's owner hid someone else's post.
    var ownerHidden: Bool? = nil
    var cycle: Int? = nil
    
    var cycleNumber: Int { cycle ?? 1 }
    var likes: [PostCount]? = nil
    var replies: [PostCount]? = nil
    
    /// The stage changes this post announces.
    var stageEvents: [PostStageEvent]? = nil

    var stageEvent: PostStageEvent? { stageEvents?.first }

    /// The database wrote this post for a stage change, so the
    /// marker says all of it.
    var isAutoStagePost: Bool { stageEvent?.autoPost == true }

    var likeCount: Int { likes?.first?.count ?? 0 }
    var replyCount: Int { replies?.first?.count ?? 0 }
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case content
        case createdAt = "created_at"
        case author
        case projectId = "project_id"
        case project
        case isHidden = "is_hidden"
        case kind
        case bestReplyId = "best_reply_id"
        case suggestionId = "suggestion_id"
        case ownerHidden = "owner_hidden"
        case cycle
        case likes
        case replies
        case stageEvents = "stage_events"
    }
}

struct PostStageEvent: Codable {
    let toStage: ProjectStage
    var cycle: Int? = nil
    var startsCycle: Bool? = nil
    var cycleName: String? = nil
    var autoPost: Bool? = nil

    var marker: String {
        startsCycle == true
            ? "Started \(ProjectCycle.title(cycle ?? 1, name: cycleName))"
            : "Moved to \(toStage.title)"
    }

    enum CodingKeys: String, CodingKey {
        case toStage = "to_stage"
        case cycle
        case startsCycle = "starts_cycle"
        case cycleName = "cycle_name"
        case autoPost = "auto_post"
    }
}

struct PostAuthor: Codable {
    
    let id: UUID
    var displayName: String
    var username: String
    var avatarUrl: String? = nil
    
    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case username 
        case avatarUrl = "avatar_url"
    }
}

struct PostProject:  Codable, Identifiable {
    let id: UUID
    let name: String
    var stage: ProjectStage? = nil
    var userId: UUID? = nil
    
    enum CodingKeys: String, CodingKey {
        case id, name, stage
        case userId = "user_id"
    }
}

/// A row count the database returns beside a post.
struct PostCount: Codable {
    let count: Int
}
