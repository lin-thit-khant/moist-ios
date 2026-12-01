//
//  HomeStageRow.swift
//  Rawdea
//

import Foundation

/// A Project's stage change as it appears in a Home feed.
struct HomeStageRow: Identifiable, Decodable {

    struct Owner: Decodable {
        let username: String
    }

    struct Source: Decodable {
        let id: UUID
        let name: String
        let userId: UUID
        let owner: Owner?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case userId = "user_id"
            case owner
        }
    }

    let id: UUID
    let toStage: ProjectStage
    let createdAt: Date
    let project: Source
    var cycle: Int? = nil
    var startsCycle: Bool? = nil
    var cycleName: String? = nil

    var marker: String {
        startsCycle == true
            ? "Started \(ProjectCycle.title(cycle ?? 1, name: cycleName))"
            : "Moved to \(toStage.title)"
    }

    enum CodingKeys: String, CodingKey {
        case id
        case toStage = "to_stage"
        case createdAt = "created_at"
        case project
        case cycle
        case startsCycle = "starts_cycle"
        case cycleName = "cycle_name"
    }
}
