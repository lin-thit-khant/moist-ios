//
//  NotificationsViewModel.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 16/11/2569 BE.
//

import Foundation
import Combine

@MainActor
final class NotificationsViewModel: ObservableObject {

    // MARK: - Data

    @Published private(set) var notifications:
        [RawdeaNotification] = []

    @Published private(set) var unreadCount = 0

    /// Results of the signed-in person's held posts.
    @Published private(set) var heldNotices: [HeldPostNotice] = []

    /// The held post whose second look is being sent.
    @Published private(set) var askingId: UUID?

    // MARK: - Loading

    @Published private(set) var isLoading = false

    @Published private(set) var hasLoaded = false

    @Published private(set) var isMarkingAll = false

    // MARK: - Errors

    @Published private(set) var errorMessage: String?

    @Published private(set) var actionErrorMessage: String?

    private let service: NotificationServicing
    private let heldPostService: HeldPostServicing

    // Identifies the latest badge request.
    private var badgeRequestID = UUID()

    // Read here, so a reload that overtakes the write
    // doesn't bring the unread mark back.
    private var readIds: Set<UUID> = []

    init(
        service: NotificationServicing? = nil,
        heldPostService: HeldPostServicing? = nil
    ) {

        self.service = service ?? NotificationService()
        self.heldPostService = heldPostService ?? HeldPostService()
    }

    private var isBusy: Bool {

        isLoading || isMarkingAll
    }

    var canMarkAllRead: Bool {

        unreadCount > 0 ||
        notifications.contains { !$0.isRead }
    }

    // MARK: - Load notifications

    func loadNotifications() async {

        guard !isBusy else {
            return
        }

        isLoading = true
        errorMessage = nil

        // Invalidate any older badge request.
        badgeRequestID = UUID()

        defer {

            isLoading = false
        }

        do {

            let loaded = try await service
                .fetchNotifications()

            // A server without hold-for-review still shows Activity.
            let held = try? await heldPostService.fetchMine()

            try Task.checkCancellation()

            // Rows are replaced only once the new ones are here.
            notifications = marked(loaded, read: readIds)
            heldNotices = held ?? heldNotices
            hasLoaded = true

            // Results on screen count as read.
            if let held, held.contains(where: { !$0.seen }) {
                try? await heldPostService.markSeen()
            }

            await updateUnreadCount()

        } catch is CancellationError {

            return

        } catch {

            guard !Task.isCancelled else {
                return
            }

            errorMessage = error.localizedDescription
        }
    }

    // MARK: - External badge refresh

    func refreshUnreadCount() async {

        guard !isBusy else {
            // The active operation will perform
            // its own badge refresh.
            return
        }

        await updateUnreadCount()
    }

    // MARK: - Latest count wins

    private func updateUnreadCount() async {

        let requestID = UUID()

        badgeRequestID = requestID

        do {

            var count = try await service
                .fetchUnreadCount()

            let held = (try? await heldPostService.fetchMine()) ?? []
            count += held.filter { !$0.seen }.count

            try Task.checkCancellation()

            guard badgeRequestID == requestID else {
                return
            }

            unreadCount = count

        } catch {

            // A failed count refresh must not
            // erase the last confirmed count.
        }
    }

    // MARK: - Mark as read

    /// Marks rows read at once and saves in the background, so
    /// opening a row never waits. If the save fails, the server's
    /// count and the next reload bring the unread mark back.
    @discardableResult
    func markAsRead(
        _ ids: [UUID]
    ) -> Task<Void, Never>? {

        let unread = notifications
            .filter { ids.contains($0.id) && !$0.isRead }
            .map(\.id)

        guard !unread.isEmpty else {
            return nil
        }

        readIds.formUnion(unread)
        notifications = marked(notifications, read: readIds)
        unreadCount = max(0, unreadCount - unread.count)

        // Older badge results are no longer valid.
        badgeRequestID = UUID()

        return Task {

            do {
                try await service.markAsRead(notificationIds: unread)
            } catch {
                readIds.subtract(unread)
            }

            await updateUnreadCount()
        }
    }

    private func marked(
        _ items: [RawdeaNotification],
        read ids: Set<UUID>
    ) -> [RawdeaNotification] {

        items.map { item in
            var item = item
            if ids.contains(item.id) {
                item.isRead = true
            }
            return item
        }
    }

    // MARK: - Mark all as read

    func markAllAsRead() async {

        guard !isBusy, canMarkAllRead else {
            return
        }

        isMarkingAll = true
        actionErrorMessage = nil

        badgeRequestID = UUID()

        defer {

            isMarkingAll = false
        }

        do {

            try await service.markAllAsRead()

            readIds.formUnion(notifications.map(\.id))
            notifications = marked(notifications, read: readIds)

            unreadCount = 0

            // Reconcile with newly arrived
            // notifications after marking all read.

            await updateUnreadCount()

        } catch {

            actionErrorMessage =
                error.localizedDescription
        }
    }

    // MARK: - Second look

    func askForSecondLook(id: UUID) async {

        guard askingId == nil else {
            return
        }

        askingId = id
        actionErrorMessage = nil

        defer {

            askingId = nil
        }

        do {

            try await heldPostService.askForSecondLook(id: id)

            heldNotices = try await heldPostService.fetchMine()

        } catch {

            actionErrorMessage =
                error.localizedDescription
        }
    }

    func clearActionError() {

        actionErrorMessage = nil
    }
}
