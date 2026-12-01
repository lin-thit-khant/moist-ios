//
//  CreatePostView.swift
//  Moist
//
//  Created by Lin Thit Khant on 2/11/2569 BE.
//


import Supabase
import SwiftUI

struct CreatePostView: View {

    @StateObject private var viewModel =
        CreatePostViewModel()

    @Environment(\.dismiss)
    private var dismiss

    @State private var content = ""

    @State private var selectedProject: Project?
    @State private var kind = PostKind.note
    @State private var movesStage = false
    @State private var authorName: String?
    @State private var authorDisplayName: String?
    @State private var authorAvatarUrl: String?
    @State private var creditedNames: [String] = []

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    /// Project chosen before Compose opened, such as from a Project screen.
    private let initialProject: Project?
    private let userId: UUID
    @State private var restoredDraft: SavedPostDraft?

    @State private var needsProjectCheck: Bool
    @State private var projectCheckMessage: String?

    @State private var isShowingProjectPicker = false
    @State private var isShowingDiscardConfirmation = false
    @State private var isShowingStageFailure = false
    @State private var heldMovedStage = false
    @State private var nonce: UUID

    let onPostCreated: (Post) -> Void

    init(
        userId: UUID,
        initialProject: Project? = nil,
        onPostCreated: @escaping (Post) -> Void
    ) {
        // An archived Project takes no new posts.
        let usable = initialProject?.isArchived == true ? nil : initialProject
        let saved = SavedPostDraft.load(for: userId)
        self.userId = userId
        _restoredDraft = State(initialValue: saved)
        _nonce = State(initialValue: saved?.nonce ?? UUID())
        self.initialProject = usable
        _content = State(initialValue: saved?.content ?? "")
        _kind = State(initialValue: saved?.kind ?? .note)
        _needsProjectCheck = State(initialValue: saved != nil)
        self.onPostCreated = onPostCreated
        _selectedProject = State(initialValue: saved == nil ? usable : nil)
    }

    // MARK: - Draft state

    private var draft: RawdeaPostDraft {
        RawdeaPostDraft(content: content)
    }

    private var hasUnsavedDraft: Bool {

        restoredDraft != nil || !content.isEmpty || kind != .note ||
        selectedProject?.id != initialProject?.id
    }

    private var draftToSave: SavedPostDraft? {
        guard hasUnsavedDraft else { return nil }
        return SavedPostDraft(
            content: content,
            projectId: needsProjectCheck ? restoredDraft?.projectId : selectedProject?.id,
            kind: kind,
            nonce: nonce
        )
    }

    private func restoreProject() async {
        guard needsProjectCheck, let restoredDraft else { return }

        do {
            var projects = try await ProjectService().fetchProjects(userId: userId)
            if let id = restoredDraft.projectId,
               !projects.contains(where: { $0.id == id }) {
                projects += try await CollaborationService()
                    .fetchContributingProjects()
            }
            guard !Task.isCancelled, needsProjectCheck else { return }
            let project = projects.first { project in
                restoredDraft.projectId.map { $0 == project.id } ?? project.isDefault
            }
            let unavailable = project?.isArchived == true ||
                (restoredDraft.projectId != nil && project == nil)
            if unavailable {
                projectCheckMessage = "The saved Project is unavailable. Choose a Project to continue."
                return
            }

            selectedProject = restoredDraft.projectId == nil ? nil : project
            needsProjectCheck = false
        } catch {
            guard !Task.isCancelled, needsProjectCheck else { return }
            projectCheckMessage = "Couldn't check the saved Project. Choose a Project to continue."
        }
    }

    /// Posting in someone else's Project as a contributor.
    private var isContribution: Bool {
        selectedProject.map { $0.userId != userId } ?? false
    }

    private var kinds: [PostKind] {
        isContribution
            ? PostKind.allCases.filter { $0 != .decision }
            : PostKind.allCases
    }

    /// Only a progress post in a chosen, unshipped Project can move it on.
    private var nextStage: ProjectStage? {
        guard !isContribution, kind == .progress,
              let stage = selectedProject?.stage else {
            return nil
        }
        switch stage {
        case .early: return .inProgress
        case .inProgress: return .shipped
        case .shipped: return nil
        }
    }

    private var placeholder: String {
        switch kind {
        case .note: "What are you thinking about? Rough is fine."
        case .question: "What do you want to ask?"
        case .progress: "What changed since last time?"
        case .decision: "What did you decide, and why?"
        }
    }

    private var canPublish: Bool {

        draft.isValid &&
        !needsProjectCheck &&
        !viewModel.isPublishing &&
        viewModel.publishedPost == nil &&
        viewModel.heldReason == nil
    }

    // MARK: - Body

    var body: some View {

        NavigationStack {

            Group {
                // The editor fills the screen. Held notes and very
                // large text scroll instead.
                if let reason = viewModel.heldReason {
                    ScrollView { padded(heldNote(reason)) }
                } else if dynamicTypeSize.isAccessibilitySize {
                    ScrollView { padded(composerBody) }
                } else {
                    padded(composerBody)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(
                RawdeaPalette.canvas
                    .ignoresSafeArea()
            )

            .navigationTitle("New post")
            .navigationBarTitleDisplayMode(.inline)

            .toolbar {

                ToolbarItem(
                    placement: .cancellationAction
                ) {

                    if viewModel.heldReason == nil {
                        Button("Cancel") {
                            requestDismissal()
                        }
                        .disabled(
                            viewModel.isPublishing
                        )
                        .frame(
                            minHeight:
                                RawdeaSpacing.minimumTouchTarget
                        )
                    }
                }

                if #available(iOS 26.0, *) {
                    // The pill draws its own background.
                    postToolbarItem
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    postToolbarItem
                }
            }
            // The tools stay above the keyboard.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if viewModel.heldReason == nil {
                    toolRow
                }
            }
            .onChange(of: viewModel.isPublishing) { _, isPublishing in
                if isPublishing {
                    AccessibilityNotification.Announcement("Posting").post()
                }
            }
            .task {
                await restoreProject()
            }
            .task {
                await loadAuthorName()
            }
            .task(id: movesStage ? nextStage : nil) {
                creditedNames = []
                guard movesStage, let nextStage,
                      let projectId = selectedProject?.id else { return }
                creditedNames = (try? await CollaborationService()
                    .creditPreview(projectId: projectId, stage: nextStage)) ?? []
            }

            // Protect unsaved drafts from
            // accidental swipe dismissal.
            //
            // A deliberate Cancel action shows
            // the discard confirmation.
            .interactiveDismissDisabled(
                (hasUnsavedDraft && viewModel.heldReason == nil) ||
                viewModel.isPublishing
            )

            .confirmationDialog(
                "Discard this post?",
                isPresented:
                    $isShowingDiscardConfirmation,
                titleVisibility: .visible
            ) {

                Button(
                    "Discard Draft",
                    role: .destructive
                ) {

                    SavedPostDraft.save(nil, for: userId)
                    dismiss()
                }

                Button("Save Draft") {
                    SavedPostDraft.save(draftToSave, for: userId)
                    dismiss()
                }

                Button(
                    "Keep Editing",
                    role: .cancel
                ) { }

            } message: {

                Text(
                    "You can save this draft on this device or discard it."
                )
            }

            // MARK: - Project picker

            .sheet(
                isPresented: $isShowingProjectPicker
            ) {

                ProjectPickerView(
                    selectedProject: Binding(
                        get: { selectedProject },
                        set: { project in
                            selectedProject = project
                            needsProjectCheck = false
                            projectCheckMessage = nil
                        }
                    )
                )
            }
        }

        .onChange(of: draftToSave) { _, updated in
            guard viewModel.publishedPost == nil,
                  viewModel.heldReason == nil else { return }
            SavedPostDraft.save(updated, for: userId)
        }

        // Remove stale errors when the user
        // starts revising the post.
        .onChange(of: kind) { _, _ in

            movesStage = false
            viewModel.clearError()
        }
        .alert(
            "Posted, but the stage didn't change",
            isPresented: $isShowingStageFailure
        ) {
            Button("OK") { finishPublishing() }
        } message: {
            Text("Your post is published. You can move the stage from the Project's options.")
        }
        .onChange(of: content) { _, _ in

            viewModel.clearError()
        }

        .onChange(
            of: selectedProject?.id
        ) { _, _ in

            movesStage = false
            // Decisions belong to the owner.
            if isContribution && kind == .decision {
                kind = .note
            }
            viewModel.clearError()
        }
    }

    // MARK: - Held for review

    private func heldNote(_ reason: HoldReason) -> some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.md) {

            RawdeaNote(
                title: "Sent for a quick check",
                message: "A moderator will look at this before it shows up. You can leave the app. We will tell you the result in Activity."
            ) {
                RawdeaNoteDetail("Reason: \(reason.text)")
                if heldMovedStage {
                    RawdeaNoteDetail("The Project stage didn't change.")
                }
            }

            RawdeaPillButton(title: "Done", isPrimary: true) {
                dismiss()
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Layout

    private func padded(_ content: some View) -> some View {

        content
            .padding(.horizontal, RawdeaSpacing.screenInset)
            .padding(.vertical, RawdeaSpacing.sm)
    }

    /// Who and where, then the text.
    private var composerBody: some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {

            HStack(alignment: .top, spacing: RawdeaSpacing.sm) {

                if !dynamicTypeSize.isAccessibilitySize {
                    RawdeaInitialAvatar(
                        name: authorName ?? "?",
                        colorName: authorDisplayName,
                        url: authorAvatarUrl
                    )
                }

                VStack(alignment: .leading, spacing: 0) {

                    if let authorName {
                        Text(authorName)
                            .font(RawdeaTypography.authorName)
                            .foregroundStyle(RawdeaPalette.primaryText)
                    }

                    projectChip
                }
            }

            if let projectCheckMessage {
                RawdeaInlineError(message: projectCheckMessage)
            } else if needsProjectCheck {
                ProgressView("Checking draft Project…")
            }

            RawdeaPostEditor(
                content: $content,
                placeholder: placeholder,
                isEnabled: !viewModel.isPublishing,
                isPlain: true
            )

            if let caption {
                Text(caption)
                    .font(RawdeaTypography.caption)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let error = viewModel.errorMessage {
                RawdeaInlineError(message: error)
            }
        }
    }

    // MARK: - Post button

    private var postToolbarItem: ToolbarItem<Void, some View> {

        ToolbarItem(placement: .confirmationAction) {
            if viewModel.heldReason == nil {
                postButton
            }
        }
    }

    private var postButton: some View {

        let isActive = canPublish || viewModel.isPublishing

        return Button {
            Task { await publish() }
        } label: {
            HStack(spacing: RawdeaSpacing.xxs) {
                if viewModel.isPublishing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(RawdeaPalette.onAccent)
                }
                Text(viewModel.isPublishing ? "Posting…" : "Post")
            }
            .font(RawdeaTypography.authorName)
            .foregroundStyle(isActive
                ? RawdeaPalette.onAccent
                : RawdeaPalette.secondaryText)
            .fixedSize()
            .padding(.horizontal, RawdeaSpacing.md)
            .padding(.vertical, RawdeaSpacing.xs)
            .background(
                isActive ? RawdeaPalette.accent : RawdeaPalette.surface,
                in: Capsule()
            )
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canPublish)
    }

    private func loadAuthorName() async {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return
        }
        let profile = try? await ProfileService()
            .fetchProfile(userId: user.id)
        authorName = profile?.username
        authorDisplayName = profile?.displayname
        authorAvatarUrl = profile?.avatarUrl
    }

    // MARK: - Project destination

    private var projectChip: some View {

        Button {

            isShowingProjectPicker = true

        } label: {

            HStack(spacing: RawdeaSpacing.xxs) {

                RawdeaInitialAvatar(
                    name: selectedProject?.name ?? "General",
                    size: RawdeaSpacing.lg,
                    font: RawdeaTypography.caption.weight(.bold)
                )

                Text("\(Text(selectedProject?.name ?? "General").bold().foregroundStyle(RawdeaPalette.link))\(selectedProject.map { " · \($0.stage.title)" } ?? "")")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Image(systemName: "chevron.down")
                    .font(RawdeaTypography.caption)
                    .accessibilityHidden(true)
            }
            .font(RawdeaTypography.metadata.weight(.semibold))
            .foregroundStyle(RawdeaPalette.primaryText)
            .padding(.horizontal, RawdeaSpacing.sm)
            .padding(.vertical, RawdeaSpacing.xs)
            .overlay {
                RoundedRectangle(cornerRadius: RawdeaSpacing.lg)
                    .strokeBorder(RawdeaPalette.activityOutline)
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isPublishing)
        .accessibilityLabel(
            "Post destination, \(selectedProject?.name ?? "General")"
        )
        .accessibilityHint(
            "Choose a Project. Every post belongs to one."
        )
    }

    // MARK: - Tool row

    private var toolRow: some View {

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xs))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.sm))

        return layout {

            kindMenu

            if let nextStage, let current = selectedProject?.stage {
                stageChoice(current: current, next: nextStage)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, RawdeaSpacing.screenInset)
        .padding(.vertical, RawdeaSpacing.xs)
        .background(RawdeaPalette.canvas)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(RawdeaPalette.divider)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }

    private var kindMenu: some View {

        Menu {
            ForEach(kinds, id: \.self) { item in
                Toggle(isOn: Binding(
                    get: { kind == item },
                    set: { _ in kind = item }
                )) {
                    Text(item.title)
                    Text(description(of: item))
                    Image(systemName: item.symbol)
                }
            }
        } label: {
            HStack(spacing: RawdeaSpacing.xxs) {
                Image(systemName: kind.symbol)
                    .accessibilityHidden(true)
                Text(kind.title)
                Image(systemName: "chevron.down")
                    .font(RawdeaTypography.caption)
                    .accessibilityHidden(true)
            }
            .font(RawdeaTypography.secondary.weight(.semibold))
            .foregroundStyle(RawdeaPalette.primaryText)
            .fixedSize()
            .padding(.horizontal, RawdeaSpacing.sm)
            .padding(.vertical, RawdeaSpacing.xs)
            .overlay {
                Capsule().strokeBorder(RawdeaPalette.activityOutline)
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .disabled(viewModel.isPublishing)
        .accessibilityLabel("Post type, \(kind.title)")
    }

    private func description(of kind: PostKind) -> String {
        switch kind {
        case .note: "A thought or an idea"
        case .question: "Ask, then pick the best answer"
        case .progress: "Share what changed"
        case .decision: "Record a choice and why"
        }
    }

    /// The one line that explains the current choice, when there is one.
    private var caption: String? {

        if let nextStage {
            guard movesStage else { return nil }
            let moved = "Followers will see \"\(selectedProject?.name ?? "Project") moved to \(nextStage.title)\" on Home."
            return creditedNames.isEmpty
                ? moved
                : "\(moved) \(CreditNames.sentence(creditedNames)) will be named."
        }

        if kind == .question {
            return "People can answer. You pick the best answer and the question closes as Answered."
        }

        return isContribution
            ? "Need a decision? Post a Question and the owner decides."
            : nil
    }

    private func stageChoice(
        current: ProjectStage,
        next: ProjectStage
    ) -> some View {

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))

        return layout {
            stageSegment("Stay in \(current.title)", moves: false)
            stageSegment("Move to \(next.title)", moves: true)
        }
        // Both halves take the height of the taller title.
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: RawdeaSpacing.buttonRadius))
        .overlay {
            RoundedRectangle(cornerRadius: RawdeaSpacing.buttonRadius)
                .strokeBorder(RawdeaPalette.activityOutline)
                .allowsHitTesting(false)
        }
        .disabled(viewModel.isPublishing)
    }

    private func stageSegment(_ title: String, moves: Bool) -> some View {

        let isSelected = movesStage == moves

        return Button {
            movesStage = moves
        } label: {
            Text(title)
                .font(RawdeaTypography.caption.weight(.semibold))
                .foregroundStyle(isSelected
                    ? RawdeaPalette.primaryText
                    : RawdeaPalette.secondaryText)
                .multilineTextAlignment(.center)
                // One line beside the kind menu; very large text wraps.
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, RawdeaSpacing.xxs)
                .padding(.vertical, RawdeaSpacing.xs)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: RawdeaSpacing.minimumTouchTarget, maxHeight: .infinity)
                .background(isSelected ? RawdeaPalette.surface : RawdeaPalette.canvas)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Dismissal

    private func requestDismissal() {

        guard !viewModel.isPublishing else {
            return
        }

        if hasUnsavedDraft {

            isShowingDiscardConfirmation = true

        } else {

            dismiss()
        }
    }

    // MARK: - Publication

    @MainActor
    private func publish() async {

        guard canPublish else {
            return
        }

        let success = await viewModel.publish(
            content: draft.trimmedContent,
            projectId: selectedProject?.id,
            kind: kind,
            newStage: movesStage ? nextStage : nil,
            nonce: nonce,
            isContribution: isContribution
        )

        guard success else {
            // Keep the draft and Project
            // selection on publication failure.
            return
        }

        SavedPostDraft.save(nil, for: userId)

        if viewModel.heldReason != nil {
            // The composer now shows the notice.
            AccessibilityNotification.Announcement("Sent for a quick check").post()
            heldMovedStage = movesStage && nextStage != nil
        } else if viewModel.stageChangeFailed {
            isShowingStageFailure = true
        } else {
            finishPublishing()
        }
    }

    private func finishPublishing() {

        guard let publishedPost = viewModel.publishedPost else {
            return
        }

        // Preserve Batch 2's successful
        // publication routing contract.
        onPostCreated(publishedPost)

        dismiss()
    }
}
