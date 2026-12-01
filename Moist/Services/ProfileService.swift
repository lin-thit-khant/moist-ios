//
//  ProfileService.swift
//  Moist
//
//  Created by Lin Thit Khant on 1/11/2569 BE.
//

import Foundation
import Supabase

struct ProfileService {
    
    private let client: SupabaseClient
    
    init(client: SupabaseClient = SupabaseManager.client) {
        self.client = client
    }
    
    func fetchCurrentProfile() async throws -> Profile {
        let user = try await client.auth.session.user
        
        return try await client
            .from("profiles")
            .select()
            .eq("id", value: user.id)
            .single()
            .execute()
            .value
    }
    
    func updateCurrentProfiel(displayName: String, username: String, bio: String) async throws -> Profile {
        let user = try await client.auth.session.user
        
        let updatedProfile = ProfileUpdate(
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username,
            bio: bio.trimmingCharacters(in: .whitespacesAndNewlines),
            updatedAt: Date()
        )
        
        try await client
            .from("profiles")
            .update(updatedProfile)
            .eq("id", value: user.id)
            .execute()
        
        return try await fetchCurrentProfile()
    }
    
    // MARK: - Photo

    /// Takes JPEG data already resized by `RawdeaAvatar.jpegData`.
    func uploadAvatar(_ data: Data) async throws -> Profile {
        let userId = try await client.auth.session.user.id
        let path = RawdeaAvatar.path(for: userId)
        let files = client.storage.from(RawdeaAvatar.bucket)

        try await files.upload(
            path,
            data: data,
            options: FileOptions(contentType: "image/jpeg", upsert: true)
        )

        let url = try files.getPublicURL(path: path)
        return try await setAvatarURL(
            RawdeaAvatar.versioned(url, at: Date()),
            userId: userId
        )
    }

    func removeAvatar() async throws -> Profile {
        let userId = try await client.auth.session.user.id
        try await deleteAvatarFile(userId: userId)
        return try await setAvatarURL(nil, userId: userId)
    }

    func deleteAvatarFile(userId: UUID) async throws {
        _ = try await client.storage
            .from(RawdeaAvatar.bucket)
            .remove(paths: [RawdeaAvatar.path(for: userId)])
    }

    private func setAvatarURL(_ url: String?, userId: UUID) async throws -> Profile {
        try await client
            .from("profiles")
            .update(AvatarUpdate(avatarUrl: url, updatedAt: Date()))
            .eq("id", value: userId)
            .execute()

        return try await fetchCurrentProfile()
    }

    func fetchProfile(userId: UUID) async throws -> Profile {
        
        return try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .single()
            .execute()
            .value
    }
}

private struct ProfileUpdate: Encodable {
    let displayName: String
    let username: String
    let bio: String
    let updatedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case username
        case bio
        case updatedAt = "updated_at"
    }
}

private struct AvatarUpdate: Encodable {
    let avatarUrl: String?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case avatarUrl = "avatar_url"
        case updatedAt = "updated_at"
    }

    // Writes null, so removing a photo clears the column.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(avatarUrl, forKey: .avatarUrl)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}
