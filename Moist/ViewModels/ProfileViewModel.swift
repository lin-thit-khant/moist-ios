//
//  ProfileViewModel.swift
//  Moist
//
//  Created by Lin Thit Khant on 1/11/2569 BE.
//

import Foundation
import Supabase
import Combine

/// A photo change waiting for Save.
enum ProfilePhotoChange: Equatable {
    case picked(Data)
    case removed
}

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: Profile?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var statusMessage: String?
    /// A reload failed while an earlier profile stays on screen.
    @Published private(set) var didRefreshFail = false
    
    private let profileService: ProfileService
    
    init(profileService: ProfileService = ProfileService()) {
        self.profileService = profileService
    }
    

    func loadProfile(userId: UUID? = nil) async {
        guard !isLoading else {
            return
        }

        isLoading = true
        errorMessage = nil
        statusMessage = nil
        didRefreshFail = false

        // A previously viewed external profile must
        // not remain visible while access is checked.
        if userId != nil {
            profile = nil
        }

        defer {
            isLoading = false
        }

        do {
            let loadedProfile: Profile

            if let userId {
                loadedProfile = try await profileService
                    .fetchProfile(userId: userId)
            } else {
                loadedProfile = try await profileService
                    .fetchCurrentProfile()
            }

            try Task.checkCancellation()

            profile = loadedProfile

        } catch is CancellationError {
            return

        } catch {
            guard !Task.isCancelled else {
                return
            }

            errorMessage = error.localizedDescription
            didRefreshFail = profile != nil
        }
    }

    func updateProfile(
        displayName: String,
        username: String,
        bio: String,
        photo: ProfilePhotoChange? = nil,
        textChanged: Bool = true
    ) async {
        guard !isSaving else { return }
        
        isSaving = true
        errorMessage = nil
        statusMessage = nil
        
        defer {
            isSaving = false
        }
        
        do {
            // The text goes first, so a taken username uploads nothing.
            if textChanged {
                profile = try await profileService.updateCurrentProfiel(
                    displayName: displayName,
                    username: username,
                    bio: bio
                )
            }

            switch photo {
            case .picked(let data):
                profile = try await profileService.uploadAvatar(data)
            case .removed:
                profile = try await profileService.removeAvatar()
            case nil:
                break
            }
            
            statusMessage = "Profile updated successfully."
        } catch {
            // 23505: the unique username constraint.
            errorMessage = (error as? PostgrestError)?.code == "23505"
                ? "That username is taken."
                : PublicationErrorMessage.from(error)
        }
    }
    
    func clearStatus() {
        statusMessage = nil
    }

    func clearMessages() {
        errorMessage = nil
        statusMessage = nil
    }
}
