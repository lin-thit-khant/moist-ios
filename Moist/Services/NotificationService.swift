//
//  NotificationService.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 16/11/2569 BE.
//


import Foundation
import Supabase

/// What Activity needs from the server.
protocol NotificationServicing {
    func fetchNotifications() async throws -> [RawdeaNotification]
    func fetchUnreadCount() async throws -> Int
    func markAsRead(notificationIds: [UUID]) async throws
    func markAllAsRead() async throws
}

struct NotificationService: NotificationServicing {

    private let client: SupabaseClient

    init(
        client: SupabaseClient = SupabaseManager.client
    ) {
        self.client = client
    }

    // MARK: - Current User

    private func currentUserId() async throws -> UUID {

        let user = try await client.auth.session.user

        return user.id
    }

    // MARK: - Fetch Notifications

    func fetchNotifications() async throws -> [RawdeaNotification] {

        let userId = try await currentUserId()

        return try await client
            .from("notifications")
            .select("""
                id,
                recipient_id,
                actor_id,
                kind,
                post_id,
                project_id,
                is_read,
                created_at,
                stage,
                item_count,
                post:posts!notifications_post_id_fkey(
                    kind,
                    content,
                    project:projects!posts_project_owner_fk(name)
                ),
                comment:post_comments!notifications_comment_id_fkey(
                    content
                ),
                project:projects!notifications_project_id_fkey(
                    name,
                    cycle,
                    cycle_name
                ),
                actor:profiles!notifications_actor_id_fkey(
                    id,
                    display_name,
                    avatar_url,
                    username
                )
                """)
            .eq("recipient_id", value: userId)
            .order("created_at", ascending: false)
            .order("id", ascending: false)
            .limit(100)
            .execute()
            .value
    }

    // MARK: - Unread Count

    func fetchUnreadCount() async throws -> Int {

        let userId = try await currentUserId()

        let response = try await client
            .from("notifications")
            .select(
                "*",
                head: true,
                count: .exact
            )
            .eq("recipient_id", value: userId)
            .eq("is_read", value: false)
            .execute()

        return response.count ?? 0
    }

    // MARK: - Mark Some as Read

    func markAsRead(
        notificationIds: [UUID]
    ) async throws {

        let userId = try await currentUserId()

        try await client
            .from("notifications")
            .update(["is_read": true])
            .in("id", values: notificationIds)
            .eq("recipient_id", value: userId)
            .execute()
    }

    // MARK: - Mark All as Read

    func markAllAsRead() async throws {

        let userId = try await currentUserId()

        try await client
            .from("notifications")
            .update(["is_read": true])
            .eq("recipient_id", value: userId)
            .eq("is_read", value: false)
            .execute()
    }
}

// MARK: - Preferences

/// Which notifications the server creates for this account.
struct NotificationPreferences: Codable, Equatable {

    var answers = true
    var stageChanges = true
    var likes = true
    var suggestions = true
    var collaboration = true

    enum CodingKeys: String, CodingKey {
        case answers
        case stageChanges = "stage_changes"
        case likes
        case suggestions
        case collaboration
    }
}

extension NotificationService {

    func fetchPreferences() async throws -> NotificationPreferences {

        let userId = try await client.auth.session.user.id

        // No row yet means everything is on.
        let rows: [NotificationPreferences] = try await client
            .from("notification_preferences")
            .select("answers, stage_changes, likes, suggestions, collaboration")
            .eq("user_id", value: userId)
            .execute()
            .value

        return rows.first ?? NotificationPreferences()
    }

    func savePreferences(
        _ preferences: NotificationPreferences
    ) async throws {

        let userId = try await client.auth.session.user.id

        try await client
            .from("notification_preferences")
            .upsert(
                NotificationPreferencesRow(
                    userId: userId,
                    answers: preferences.answers,
                    stageChanges: preferences.stageChanges,
                    likes: preferences.likes,
                    suggestions: preferences.suggestions,
                    collaboration: preferences.collaboration
                ),
                onConflict: "user_id",
                returning: .minimal
            )
            .execute()
    }
}

private struct NotificationPreferencesRow: Encodable {

    let userId: UUID
    let answers: Bool
    let stageChanges: Bool
    let likes: Bool
    let suggestions: Bool
    let collaboration: Bool

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case answers
        case stageChanges = "stage_changes"
        case likes
        case suggestions
        case collaboration
    }
}
