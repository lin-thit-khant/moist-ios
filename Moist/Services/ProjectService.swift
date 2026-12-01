//
//  ProjectService.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 7/11/2569 BE.
//

import Foundation
import Supabase

struct ProjectService {
    
    private let client: SupabaseClient
    
    init(client: SupabaseClient = SupabaseManager.client) {
        self.client = client
    }
    
    func fetchProjects(userId: UUID) async throws -> [Project] {
        try await client
            .from("projects")
            .select()
            .eq("user_id", value: userId)
            .order("created_at", ascending: false)
            .execute()
            .value
    }
    
    func createProject(name: String) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .insert(NewProject(userId: user.id, name: name))
            .select()
            .single()
            .execute()
            .value
    }
    
    func fetchProject(id: UUID) async throws -> Project {
        try await client
            .from("projects")
            .select()
            .eq("id", value: id)
            .single()
            .execute()
            .value
    }
    
    func renameProject(
        projectId: UUID,
        name: String
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["name": name])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    func setArchived(
        projectId: UUID,
        archived: Bool
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["is_archived": archived])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    func setHidden(
        projectId: UUID,
        hidden: Bool
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["is_hidden": hidden])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    // Records a stage history event. postId optionally links
    // the post, from this Project, that announced the change.
    // A note is published as that post instead.
    func setStage(
        projectId: UUID,
        stage: ProjectStage,
        postId: UUID? = nil,
        note: String? = nil
    ) async throws -> Project {
        var parameters = [
            "p_project_id": projectId.uuidString,
            "p_stage": stage.rawValue
        ]
        parameters["p_post_id"] = postId?.uuidString
        parameters["p_note"] = note
        
        return try await client
            .rpc("rawdea_set_project_stage", params: parameters)
            .execute()
            .value
    }
    
    func fetchStageEvents(
        projectId: UUID
    ) async throws -> [ProjectStageEvent] {
        try await client
            .from("project_stage_events")
            .select("""
                *,
                credits: project_stage_credits(
                    user_id,
                    person: profiles!project_stage_credits_user_id_fkey(username, avatar_url)
                )
                """)
            .eq("project_id", value: projectId)
            .order("created_at", ascending: false)
            .execute()
            .value
    }
    
    func setDescription(
        projectId: UUID,
        description: String
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["description": description
                .trimmingCharacters(in: .whitespacesAndNewlines)])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    /// The description and category together. A nil category clears it.
    func setDetails(
        projectId: UUID,
        description: String,
        category: ProjectCategory?
    ) async throws -> Project {
        let user = try await client.auth.session.user
        let fields: [String: String?] = [
            "description": description
                .trimmingCharacters(in: .whitespacesAndNewlines),
            "category": category?.rawValue
        ]
        
        return try await client
            .from("projects")
            .update(fields)
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    /// Recent stage changes of visible Projects, newest first.
    func fetchRecentStageRows(limit: Int = 50) async throws -> [HomeStageRow] {
        try await client
            .from("project_stage_events")
            .select("""
                id,
                to_stage,
                created_at,
                cycle,
                starts_cycle,
                cycle_name,
                project: projects!inner(
                    id,
                    name,
                    user_id,
                    owner: profiles!projects_user_id_fkey(username)
                )
                """)
            .eq("project.is_hidden", value: false)
            .eq("project.is_archived", value: false)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }
    
    func startCycle(
        projectId: UUID,
        note: String,
        name: String,
        stage: ProjectStage
    ) async throws -> Project {
        try await client
            .rpc("rawdea_start_cycle", params: [
                "p_project_id": projectId.uuidString,
                "p_note": note,
                "p_name": name,
                "p_stage": stage.rawValue
            ])
            .execute()
            .value
    }
    
    func undoCycle(projectId: UUID) async throws -> Project {
        try await client
            .rpc("rawdea_undo_cycle", params: ["p_project_id": projectId.uuidString])
            .execute()
            .value
    }
    
    func setSuggestionsEnabled(
        projectId: UUID,
        enabled: Bool
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["suggestions_enabled": enabled])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
    
    func setPinned(
        projectId: UUID,
        pinned: Bool
    ) async throws -> Project {
        let user = try await client.auth.session.user
        
        return try await client
            .from("projects")
            .update(["is_pinned": pinned])
            .eq("id", value: projectId)
            .eq("user_id", value: user.id)
            .select()
            .single()
            .execute()
            .value
    }
}

private struct NewProject: Encodable {
    let userId: UUID
    let name: String
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case name
    }
}
