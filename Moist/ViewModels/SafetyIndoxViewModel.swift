//
//  SafetyIndoxViewModel.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 20/11/2569 BE.
//


import Foundation
import Combine

@MainActor
final class SafetyInboxViewModel: ObservableObject {

    @Published private(set) var requests:
        [ModerationSafetyRequest] = []

    @Published private(set) var isLoading = false
    @Published private(set) var isResponding = false
    @Published private(set) var errorMessage: String?

    private let service: SafetyService
    private let fetchInbox: (SafetyInboxStatus) async throws -> [ModerationSafetyRequest]
    private var latestLoadID: UUID?

    init(
        service: SafetyService = SafetyService(),
        fetchInbox: ((SafetyInboxStatus) async throws -> [ModerationSafetyRequest])? = nil
    ) {
        self.service = service
        self.fetchInbox = fetchInbox ?? { try await service.inbox(status: $0) }
    }

    func load(status: SafetyInboxStatus) async {

        guard !Task.isCancelled else { return }

        let loadID = UUID()
        latestLoadID = loadID

        isLoading = true
        errorMessage = nil

        defer {
            if latestLoadID == loadID {
                isLoading = false
            }
        }

        do {
            let results = try await fetchInbox(status)
            guard latestLoadID == loadID, !Task.isCancelled else { return }
            requests = results
        } catch {
            guard latestLoadID == loadID, !Task.isCancelled else { return }
            requests = []
            errorMessage = error.localizedDescription
        }
    }

    func resolve(
        requestId: UUID,
        response: String
    ) async -> Bool {

        guard !isResponding else { return false }

        let cleaned = response.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard (10...2000).contains(cleaned.count) else {
            errorMessage =
                "A response of 10 to 2000 characters is required."
            return false
        }

        isResponding = true
        errorMessage = nil

        defer { isResponding = false }

        do {
            try await service.respond(
                requestId: requestId,
                response: cleaned
            )

            return true

        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
