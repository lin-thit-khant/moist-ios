//
//  Project.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 7/11/2569 BE.
//

import Foundation

enum ProjectStage: String, Codable, CaseIterable {
    case early
    case inProgress = "in_progress"
    case shipped
    
    var title: String {
        switch self {
        case .early: "Early"
        case .inProgress: "In progress"
        case .shipped: "Shipped"
        }
    }
}

/// The tag a Project's card shows. The database allows only these.
enum ProjectCategory: String, Codable, CaseIterable {
    case software
    case design
    case writing
    case art
    case music
    case craft
    case making
    case research
    case foodGarden = "food_garden"
    case other

    var title: String {
        switch self {
        case .software: "Software"
        case .design: "Design"
        case .writing: "Writing"
        case .art: "Art"
        case .music: "Music"
        case .craft: "Craft"
        case .making: "Making"
        case .research: "Research"
        case .foodGarden: "Food & garden"
        case .other: "Other"
        }
    }
}

/// Someone named for work in a stage.
struct StageCredit: Codable {
    let userId: UUID
    var person: Person? = nil

    struct Person: Codable {
        let username: String
        var avatarUrl: String? = nil

        enum CodingKeys: String, CodingKey {
            case username
            case avatarUrl = "avatar_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case person
    }
}

struct ProjectStageEvent: Identifiable, Codable {
    let id: UUID
    let projectId: UUID
    let fromStage: ProjectStage
    let toStage: ProjectStage
    let postId: UUID?
    let createdAt: Date
    var credits: [StageCredit]? = nil
    var cycle: Int? = nil
    var startsCycle: Bool? = nil
    var cycleName: String? = nil
    
    var cycleNumber: Int { cycle ?? 1 }
    
    var creditNames: [String] {
        (credits ?? []).compactMap(\.person?.username).sorted()
    }
    
    /// "Moved to In progress · with maya and ravi".
    var marker: String {
        if startsCycle == true {
            return "Started \(ProjectCycle.title(cycleNumber, name: cycleName))"
        }
        let move = "Moved to \(toStage.title)"
        let names = creditNames
        return names.isEmpty
            ? move
            : "\(move) · with \(CreditNames.sentence(names))"
    }
    
    enum CodingKeys: String, CodingKey {
        case credits
        case cycle
        case startsCycle = "starts_cycle"
        case cycleName = "cycle_name"
        case id
        case projectId = "project_id"
        case fromStage = "from_stage"
        case toStage = "to_stage"
        case postId = "post_id"
        case createdAt = "created_at"
    }
}

struct Project: Identifiable, Codable, Equatable {
    let id: UUID
    let userId: UUID
    var name: String
    let createdAt: Date
    var isArchived: Bool
    var isHidden: Bool
    var isPinned: Bool
    var stage: ProjectStage
    var stageChangedAt: Date
    let isDefault: Bool
    var about: String = ""
    var category: ProjectCategory? = nil
    var suggestionsEnabled: Bool? = nil
    var cycle: Int? = nil
    var cycleName: String? = nil
    var cycleStartedAt: Date? = nil
    
    var cycleNumber: Int { cycle ?? 1 }
    
    /// The Project page's second badge, when it is out of sight.
    var outOfSightTitle: String? {
        isArchived ? "Archived" : isHidden ? "Hidden" : nil
    }
    
    /// Undo is offered for a day. The server also checks that
    /// nothing else was posted and nobody joined.
    func canOfferUndoCycle(at now: Date = .now) -> Bool {
        guard cycleNumber > 1, let cycleStartedAt else { return false }
        return now.timeIntervalSince(cycleStartedAt) < 86_400
    }
    
    /// Contributors pause at Shipped and while out of sight.
    var takesContributions: Bool {
        !isDefault && !isHidden && !isArchived && stage != .shipped
    }
    
    /// The server decides who may suggest. This hides the button
    /// when nobody can.
    var takesSuggestions: Bool {
        (suggestionsEnabled ?? true) &&
        !isDefault && !isHidden && !isArchived && stage != .shipped
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case name
        case createdAt = "created_at"
        case isArchived = "is_archived"
        case isHidden = "is_hidden"
        case isPinned = "is_pinned"
        case stage
        case stageChangedAt = "stage_changed_at"
        case isDefault = "is_default"
        case about = "description"
        case category
        case suggestionsEnabled = "suggestions_enabled"
        case cycle
        case cycleName = "cycle_name"
        case cycleStartedAt = "cycle_started_at"
    }
}
