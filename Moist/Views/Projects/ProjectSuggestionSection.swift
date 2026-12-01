//
//  ProjectSuggestionSection.swift
//  Rawdea
//

import SwiftUI

/// Suggestions on the Project screen: followers send and track
/// them from an inbox button. The owner opens the ones waiting from
/// the Project menu.
struct ProjectSuggestionInbox: ViewModifier {

    let project: Project
    /// Off for the default Project and while signed out.
    let isEnabled: Bool
    let isOwner: Bool
    let isFollowing: Bool
    /// The owner's waiting count, listed in the Project menu.
    @Binding var waitingCount: Int

    @State private var count = 0
    @State private var isSuggesting = false
    @State private var isShowingActions = false
    /// Runs once the sheet of actions has closed.
    @State private var pendingAction: PostOption?
    /// Active contributors post directly instead.
    @State private var isContributor = false

    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute

    private var canSuggest: Bool {
        !isOwner && !isContributor && isFollowing && project.takesSuggestions
    }

    func body(content: Content) -> some View {

        content
            .toolbar {
                if isEnabled && !isOwner && (canSuggest || count > 0) {
                    // A flat symbol, without the glass circle.
                    if #available(iOS 26.0, *) {
                        ToolbarItem(placement: .topBarTrailing) {
                            inboxButton
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            inboxButton
                        }
                    }
                }
            }
            .sheet(
                isPresented: $isShowingActions,
                onDismiss: {
                    pendingAction?.action()
                    pendingAction = nil
                }
            ) {
                PostOptionsSheet(options: actions) { option in
                    pendingAction = option
                    isShowingActions = false
                }
            }
            .sheet(isPresented: $isSuggesting) {
                SuggestUpdateSheet(project: project) {
                    await load()
                }
            }
            // Reloads after answering, and when the stage moves.
            .onAppear { Task { await load() } }
            .onChange(of: project.stage) { _, _ in
                Task { await load() }
            }
            .onChange(of: isEnabled) { _, _ in
                Task { await load() }
            }
            .onChange(of: isOwner) { _, _ in
                Task { await load() }
            }
    }

    // With both something to send and something sent, the button
    // offers the two.
    private var inboxButton: some View {

        Button {
            if canSuggest && count > 0 {
                isShowingActions = true
            } else if canSuggest {
                isSuggesting = true
            } else {
                openList()
            }
        } label: {
            inboxSymbol
                .frame(
                    width: RawdeaSpacing.minimumTouchTarget,
                    height: RawdeaSpacing.minimumTouchTarget
                )
                .contentShape(Rectangle())
        }
        .accessibilityLabel(
            canSuggest && count > 0
                ? "Suggestions"
                : canSuggest ? "Suggest an update" : label
        )
        .accessibilityIdentifier("project-suggest-action")
    }

    private var actions: [PostOption] {
        [
            PostOption(title: "Suggest an update", symbol: "square.and.pencil") {
                isSuggesting = true
            },
            PostOption(title: label, symbol: "tray.full") {
                openList()
            }
        ]
    }

    private var inboxSymbol: some View {
        Image(systemName: "tray")
    }

    private func openList() {
        openPostRoute?(isOwner
            ? .suggestions(project.id)
            : .mySuggestions(project.id))
    }

    private var label: String {
        if isOwner {
            return count == 1 ? "1 suggestion waiting" : "\(count) suggestions waiting"
        }
        return "Your suggestions (\(count))"
    }

    // A failed check only hides the shortcut.
    private func load() async {
        guard isEnabled else { return }
        let service = SuggestionService()
        if isOwner {
            count = (try? await service.fetchWaiting(projectId: project.id).count) ?? 0
            waitingCount = count
        } else {
            count = (try? await service.fetchMine(projectId: project.id).count) ?? 0
            let membership = try? await CollaborationService()
                .fetchMyMembership(projectId: project.id)
            isContributor = membership?.status == .active
        }
    }
}
