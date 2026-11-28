//
//  CreatePostViewModel.swift
//  Moist
//
//  Created by Lin Thit Khant on 2/11/2569 BE.
//

import Foundation
import Combine

@MainActor
final class CreatePostViewModel: ObservableObject {
    
    @Published private(set) var isPublishing = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var publishedPost: Post?

    /// Set when the post was sent to a moderator instead of published.
    @Published private(set) var heldReason: HoldReason?
    
    /// The post was published, but its Project's stage was not moved.
    @Published private(set) var stageChangeFailed = false
    
    private let postService: PostService
    private let projectService: ProjectService
    private let heldPostService: HeldPostService
    private let collaborationService: CollaborationService
    
    init(
        postService: PostService = PostService(),
        projectService: ProjectService = ProjectService(),
        heldPostService: HeldPostService? = nil,
        collaborationService: CollaborationService? = nil
    ) {
        self.postService = postService
        self.projectService = projectService
        self.heldPostService = heldPostService ?? HeldPostService()
        self.collaborationService = collaborationService ?? CollaborationService()
    }
    
    func publish(
        content: String,
        projectId: UUID? = nil,
        kind: PostKind = .note,
        newStage: ProjectStage? = nil,
        nonce: UUID? = nil,
        isContribution: Bool = false
    ) async -> Bool {
        guard !isPublishing else { return false }
        
        let trimmedContent = content.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        
        guard !trimmedContent.isEmpty else {
            errorMessage = "Write something before publishing"
            return false
        }
        
        guard RawdeaTextLength.count(trimmedContent) <=
                RawdeaPostDraft.characterLimit else {

            errorMessage = "Posts can be up to 500 characters."

            return false
        }
        
        isPublishing = true
        errorMessage = nil
        publishedPost = nil
        
        defer {
            isPublishing = false
        }
        
        let submissionId = nonce.map {
            SavedPostDraft.submissionId(
                nonce: $0,
                content: trimmedContent,
                projectId: projectId,
                kind: kind
            )
        }
        
        do {
            let post: Post
            do {
                post = try await postService.createPost(
                    content: trimmedContent,
                    projectId: projectId,
                    kind: kind,
                    id: submissionId
                )
            } catch {
                // An earlier send arrived but its answer was lost.
                guard let submissionId,
                      PublicationErrorMessage.isAlreadyPosted(error),
                      let earlier = try await postService
                          .fetchPost(postId: submissionId)
                else { throw error }
                post = earlier
            }
            publishedPost = post
            
            // The post is already public here, so a failed
            // stage move must not be reported as a failed post.
            if let newStage, let projectId {
                do {
                    _ = try await projectService.setStage(
                        projectId: projectId,
                        stage: newStage,
                        postId: post.id
                    )
                } catch {
                    stageChangeFailed = true
                }
            }
            
            return true
        } catch {
            guard HoldReason.from(error) != nil else {
                errorMessage = PublicationErrorMessage.from(error)
                return false
            }
            
            // The server refused to publish it directly.
            // Send it to the moderator queue.
            do {
                // A contributor's post is queued for the Project
                // they don't own.
                if isContribution, let projectId {
                    heldReason = try await collaborationService
                        .holdContribution(
                            content: trimmedContent,
                            projectId: projectId,
                            kind: kind,
                            id: submissionId
                        )
                } else {
                    heldReason = try await heldPostService.hold(
                        content: trimmedContent,
                        projectId: projectId,
                        kind: kind,
                        id: submissionId
                    )
                }
                return true
            } catch {
                errorMessage = PublicationErrorMessage.from(error)
                return false
            }
        }
    }
    
    func clearError() {
        errorMessage = nil
    }
}
