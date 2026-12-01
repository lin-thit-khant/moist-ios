//
//  ProjectDetailView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 7/11/2569 BE.
//


import SwiftUI
import Supabase

struct ProjectDetailView: View {

    let project: Project
    let projects: [Project]
    var onProjectChanged: () async -> Void = {}

    @StateObject private var viewModel =
        FeedViewModel()

    @StateObject private var followViewModel =
        ProjectFollowViewModel()

    @State private var selectedPostForEditing: Post?
    @State private var selectedPostForMoving: Post?
    @State private var currentUserId: UUID?
    @State private var ownerProfile: Profile?

    // Owner actions
    @StateObject private var projectsViewModel = ProjectsViewModel()
    @State private var projectToRename: Project?

    // Timeline
    @State private var stageEvents: [ProjectStageEvent] = []
    @State private var kindFilter: PostKind?
    @State private var changedProject: Project?
    /// The stage being moved to, while its note is written.
    @State private var stageChange: StageChange?
    @State private var waitingSuggestions = 0
    @State private var isShowingOwnerOptions = false
    /// Runs once the options sheet has closed.
    @State private var pendingOwnerOption: PostOption?
    @State private var movedProject: Project?
    @State private var stageErrorMessage: String?
    @State private var section = ProjectSection.timeline
    /// The tapped tab; its underline moves first, then the rows.
    @State private var selectedTab = ProjectSection.timeline
    @State private var sectionOpacity = 1.0
    @State private var followers: [PostAuthor]?
    @State private var contributors: [ProjectMember] = []
    @State private var seenBefore: Date?
    @State private var isEditingDescription = false

    // Cycles
    @State private var cycleChoice = CycleChoice.current
    @State private var isStartingCycle = false
    @State private var isConfirmingUndoCycle = false
    @State private var recap: CycleRecap?

    private let projectService = ProjectService()

    /// The newest copy, including a stage moved on this screen.
    private var current: Project {
        changedProject ?? project
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.rawdeaCreatePostInProject) private var createPostInProject
    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute

    @ScaledMetric(relativeTo: .footnote)
    private var filterWidth: CGFloat = 104

    private var isOwner: Bool {
        currentUserId == project.userId
    }

    var body: some View {

        projectPosts
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .background(
            RawdeaPalette.canvas
                .ignoresSafeArea()
        )
        .navigationTitle("")
        .sheet(item: $stageChange, onDismiss: showStageChange) { change in
            StageNoteSheet(projectId: project.id, stage: change.stage) {
                movedProject = $0
            }
        }
        .sheet(isPresented: $isStartingCycle) {
            StartCycleSheet(project: current) { started in
                changedProject = started
                cycleChoice = .current
                await reloadTimeline()
                await onProjectChanged()
            }
        }
        .sheet(item: $recap) { shown in
            CycleRecapSheet(recap: shown) {
                cycleChoice = .past(shown.number)
            }
        }
        .confirmationDialog(
            "Undo Cycle \(current.cycleNumber)?",
            isPresented: $isConfirmingUndoCycle,
            titleVisibility: .visible
        ) {
            Button("Undo cycle", role: .destructive) {
                Task { await undoCycle() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The opening note is deleted and the Project returns to Shipped.")
        }
        // A fresh copy from the parent replaces this screen's own.
        .onChange(of: project) { old, new in
            changedProject = nil
            if old.cycle != new.cycle {
                cycleChoice = .current
                Task { await loadStageEvents() }
            }
        }
        .sheet(isPresented: $isEditingDescription) {
            ProjectDescriptionSheet(project: current) { updated in
                changedProject = updated
                await onProjectChanged()
            }
        }
        .task(id: section) {
            let members = try? await CollaborationService()
                .fetchMembers(projectId: project.id)
            contributors = members?.filter { $0.status == .active } ?? []
        }
        .task(id: followViewModel.followerCount) {
            followers = try? await FollowingService()
                .fetchProjectFollowers(projectId: project.id)
        }
        .task(id: project.id) {
            await loadStageEvents()
        }
        // Opening a followed Project clears its unread count.
        .task(id: followViewModel.isFollowing) {
            if followViewModel.isFollowing {
                let service = FollowingService()
                // Kept so this visit can mark what was new.
                seenBefore = try? await service
                    .fetchProjectLastSeen()[project.id]
                try? await service
                    .markProjectSeen(projectId: project.id)
            }
        }
        .alert(
            "Couldn't change the Project",
            isPresented: Binding(
                get: { stageErrorMessage != nil },
                set: { if !$0 { stageErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(stageErrorMessage ?? "")
        }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(ProjectSuggestionInbox(
            project: current,
            isEnabled: !current.isDefault && currentUserId != nil,
            isOwner: isOwner,
            isFollowing: followViewModel.isFollowing,
            waitingCount: $waitingSuggestions
        ))
        .toolbar {
            if showsFollowButton {
                // The pill is its own shape, without the glass behind it.
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarTrailing) {
                        followButton
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        followButton
                    }
                }
            }

            if isOwner {
                // A flat symbol, without the glass circle.
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarTrailing) {
                        ownerMenu
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        ownerMenu
                    }
                }
            }
        }
        .sheet(
            isPresented: $isShowingOwnerOptions,
            onDismiss: {
                pendingOwnerOption?.action()
                pendingOwnerOption = nil
            }
        ) {
            PostOptionsSheet(options: ownerOptions) { option in
                pendingOwnerOption = option
                isShowingOwnerOptions = false
            }
        }
        .sheet(item: $projectToRename) { project in
            ProjectRenameSheet(
                viewModel: projectsViewModel,
                project: project,
                onRenamed: onProjectChanged
            )
        }
        .alert(
            "Couldn't update Project",
            isPresented: Binding(
                get: {
                    projectToRename == nil &&
                    projectsViewModel.errorMessage != nil
                },
                set: { presented in
                    if !presented {
                        projectsViewModel.clearError()
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                projectsViewModel.clearError()
            }
        } message: {
            Text(projectsViewModel.errorMessage ?? "")
        }

        // MARK: - Load posts

        .task(id: project.id) {

            await viewModel.loadPosts(
                projectId: project.id
            )
        }

        // MARK: - Load follow state

        .task(id: project.id) {

            await followViewModel.load(
                project: project
            )
        }

        // MARK: - Load owner

        .task(id: project.userId) {
            ownerProfile = try? await ProfileService()
                .fetchProfile(userId: project.userId)
        }

        // MARK: - Identify viewer

        .task {

            if let user = try? await SupabaseManager
                .client.auth.session.user {

                currentUserId = user.id
            }
        }

        // MARK: - Edit

        .sheet(item: $selectedPostForEditing) { post in

            EditPostView(
                post: post,
                viewModel: viewModel
            )
        }

        // MARK: - Move

        .sheet(item: $selectedPostForMoving) { post in

            MovePostToProjectView(
                post: post,
                projects: projects,
                onMoved: {

                    await viewModel.loadPosts(
                        projectId: project.id
                    )
                }
            )
        }

        // MARK: - Delete error

        .alert(
            "Couldn't delete post",
            isPresented: Binding(
                get: {
                    viewModel.deletionErrorMessage != nil
                },
                set: { presented in

                    if !presented {
                        viewModel.clearDeletionError()
                    }
                }
            )
        ) {

            Button("OK", role: .cancel) {

                viewModel.clearDeletionError()
            }

        } message: {

            Text(
                viewModel.deletionErrorMessage ?? ""
            )
        }

        // MARK: - Visibility error

        .alert(
            "Couldn't change post visibility",
            isPresented: Binding(
                get: {
                    viewModel.visibilityErrorMessage != nil
                },
                set: { presented in

                    if !presented {
                        viewModel.clearVisibilityError()
                    }
                }
            )
        ) {

            Button("OK", role: .cancel) {

                viewModel.clearVisibilityError()
            }

        } message: {

            Text(
                viewModel.visibilityErrorMessage ?? ""
            )
        }
    }

    // MARK: - Owner menu

    private var ownerMenu: some View {
        Button {
            isShowingOwnerOptions = true
        } label: {
            if projectsViewModel.isUpdating {
                ProgressView()
            } else {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    // Suggestions are waiting inside. The dot sits
                    // above the last dot, clear of the symbol.
                    .overlay(alignment: .topTrailing) {
                        if !current.isDefault && waitingSuggestions > 0 {
                            Circle()
                                .fill(RawdeaPalette.activityRed)
                                .frame(width: 7, height: 7)
                                .offset(x: 4, y: -8)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(
                        width: RawdeaSpacing.minimumTouchTarget,
                        height: RawdeaSpacing.minimumTouchTarget,
                        alignment: .trailing
                    )
                    .contentShape(Rectangle())
            }
        }
        .disabled(projectsViewModel.isUpdating)
        .accessibilityLabel("Project options")
    }

    private var ownerOptions: [PostOption] {

        var options: [PostOption] = []

        if !current.isDefault {
            options.append(PostOption(
                title: waitingSuggestions == 0
                    ? "Suggestions"
                    : waitingSuggestions == 1
                        ? "1 suggestion waiting"
                        : "\(waitingSuggestions) suggestions waiting",
                symbol: "tray"
            ) {
                openPostRoute?(.suggestions(project.id))
            })
        }

        for stage in ProjectStage.allCases where stage != current.stage {
            options.append(PostOption(
                title: "Move to \(stage.title)",
                symbol: "arrow.right.circle"
            ) {
                stageChange = StageChange(stage: stage)
            })
        }

        options.append(PostOption(
            title: "Category and description",
            symbol: "text.alignleft"
        ) {
            isEditingDescription = true
        })

        if !current.isDefault {
            options.append(PostOption(title: "Contributors", symbol: "person.2") {
                openPostRoute?(.contributors(project.id))
            })

            let isOn = current.suggestionsEnabled ?? true
            options.append(PostOption(
                title: isOn ? "Turn Suggestions Off" : "Turn Suggestions On",
                symbol: isOn ? "bell.slash" : "bell"
            ) {
                Task { await toggleSuggestions() }
            })
        }

        options.append(PostOption(title: "Rename", symbol: "pencil") {
            projectToRename = project
        })

        options.append(PostOption(
            title: project.isPinned ? "Unpin" : "Pin",
            symbol: project.isPinned ? "pin.slash" : "pin"
        ) {
            runOwnerAction {
                await projectsViewModel.setPinned(
                    projectId: project.id,
                    pinned: !project.isPinned
                )
            }
        })

        options.append(PostOption(
            title: project.isHidden ? "Make Public" : "Hide",
            symbol: project.isHidden ? "eye" : "eye.slash"
        ) {
            runOwnerAction {
                await projectsViewModel.setHidden(
                    projectId: project.id,
                    hidden: !project.isHidden
                )
            }
        })

        options.append(PostOption(
            title: project.isArchived ? "Unarchive" : "Archive",
            symbol: "archivebox"
        ) {
            runOwnerAction {
                await projectsViewModel.setArchived(
                    projectId: project.id,
                    archived: !project.isArchived
                )
            }
        })

        return options
    }

    private func runOwnerAction(
        _ action: @escaping () async -> Bool
    ) {
        Task {
            if await action() {
                await onProjectChanged()
            }
        }
    }

    // MARK: - Suggestions

    private func toggleSuggestions() async {
        do {
            changedProject = try await projectService.setSuggestionsEnabled(
                projectId: project.id,
                enabled: !(current.suggestionsEnabled ?? true)
            )
            await onProjectChanged()
        } catch {
            stageErrorMessage = PublicationErrorMessage.from(error)
        }
    }

    // MARK: - Stage

    private func loadStageEvents() async {
        // The timeline still reads without its stage history.
        if let events = try? await projectService
            .fetchStageEvents(projectId: project.id) {
            stageEvents = events
        }
    }

    // Once the sheet is gone, so the move is seen.
    private func showStageChange() {

        guard let updated = movedProject else { return }
        movedProject = nil

        Task {
            await viewModel.loadPosts(projectId: project.id)
            let events = try? await projectService
                .fetchStageEvents(projectId: project.id)
            // Together, so the track, heading and new row move as one.
            // Reduce Motion: the list does not slide.
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.6)) {
                changedProject = updated
                stageEvents = events ?? stageEvents
            }
            await onProjectChanged()
        }
    }

    // MARK: - Header

    private var ownerName: String? {
        guard let ownerProfile else { return nil }
        let name = ownerProfile.displayname.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? ownerProfile.username : name
    }

    private var projectHeader: some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.sm) {

            // The four rows that scan first. The timeline has the rest.
            RawdeaProjectSummary(
                project: current,
                updatedAt: viewModel.isLoading && viewModel.posts.isEmpty
                    ? nil
                    : ProjectTimeline.lastUpdated(
                        posts: viewModel.posts,
                        stageChangedAt: current.stageChangedAt
                    ),
                isHeader: true,
                headline: ProjectTimeline.headline(
                    posts: viewModel.posts,
                    cycle: current.cycleNumber
                ),
                onHeadline: { openPostRoute?(.discussion($0.id)) }
            )

            if !current.isDefault && currentUserId != nil && !isOwner {
                ProjectContributorSection(project: current)
            }

            if let error = followViewModel.errorMessage {

                RawdeaInlineError(message: error)

                if !followViewModel.hasLoaded {
                    Button("Retry Follow Status") {
                        Task {
                            await followViewModel.load(project: project)
                        }
                    }
                    .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.xs)
    }

    // MARK: - Timeline context

    private var showsCycleControls: Bool {
        isOwner && !current.isDefault && !current.isHidden && !current.isArchived &&
        (current.stage == .shipped || current.canOfferUndoCycle())
    }

    private var showsShippedCredit: Bool {
        current.stage == .shipped && !shippedCredit.isEmpty
    }

    /// The cycle, shipped credit and cycle button, above the rows.
    private var timelineContext: some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.sm) {

            if current.cycleNumber > 1 {
                Text(ProjectCycle.title(current.cycleNumber, name: current.cycleName))
                    .font(RawdeaTypography.secondary.weight(.semibold))
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if showsShippedCredit {
                shippedByline
            }

            if showsCycleControls {
                cycleControls
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.sm)
    }

    // MARK: - Shipped credit

    /// The people named when the Project last shipped.
    private var shippedCredit: [String] {
        currentCycleEvents.first { $0.toStage == .shipped }?.creditNames ?? []
    }

    /// Credit lines store usernames. The colour comes from the display
    /// name, and the credit keeps the photo of someone who has left.
    private func creditPerson(_ username: String) -> (displayName: String?, avatarUrl: String?) {
        if username == ownerProfile?.username {
            return (ownerName, ownerProfile?.avatarUrl)
        }
        let member = contributors.first { $0.person?.username == username }?.person
        let credited = currentCycleEvents
            .flatMap { $0.credits ?? [] }
            .first { $0.person?.username == username }?.person
        return (member?.displayName, member?.avatarUrl ?? credited?.avatarUrl)
    }

    private var shippedByline: some View {

        let owner = ownerProfile?.username ?? "the owner"
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xs))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xs))

        return layout {
            HStack(spacing: -RawdeaSpacing.xs) {
                ForEach([owner] + shippedCredit.prefix(5), id: \.self) { name in
                    RawdeaInitialAvatar(
                        name: name,
                        colorName: creditPerson(name).displayName,
                        size: RawdeaSpacing.xl,
                        font: RawdeaTypography.caption.weight(.bold),
                        url: creditPerson(name).avatarUrl
                    )
                    .overlay {
                        Circle().strokeBorder(RawdeaPalette.canvas, lineWidth: 2)
                    }
                }
            }
            .accessibilityHidden(true)

            Text("Shipped by \(owner) with \(CreditNames.sentence(shippedCredit))")
                .font(RawdeaTypography.secondary)
                .foregroundStyle(RawdeaPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Cycles

    private var currentCycleEvents: [ProjectStageEvent] {
        stageEvents.filter { $0.cycleNumber == current.cycleNumber }
    }

    @ViewBuilder
    private var cycleControls: some View {

        if current.stage == .shipped {
            RawdeaPillButton(title: "Start next cycle", isPrimary: true) {
                isStartingCycle = true
            }
        } else if current.canOfferUndoCycle() {
            RawdeaPillButton(title: "Undo Cycle \(current.cycleNumber)") {
                isConfirmingUndoCycle = true
            }
        }
    }

    private func undoCycle() async {
        do {
            let updated = try await projectService.undoCycle(projectId: project.id)
            changedProject = updated
            cycleChoice = .current
            await reloadTimeline()
            await onProjectChanged()
        } catch {
            stageErrorMessage = CollaborationErrorMessage.from(error)
        }
    }

    private func reloadTimeline() async {
        await loadStageEvents()
        await viewModel.loadPosts(projectId: project.id)
    }

    private var showsFollowButton: Bool {
        followViewModel.hasLoaded &&
        !followViewModel.isOwnProject &&
        !current.isHidden &&
        !current.isArchived
    }

    private var followButton: some View {

        RawdeaFollowButton(
            isFollowing: followViewModel.isFollowing,
            isUpdating: followViewModel.isUpdating,
            isCompact: true,
            followLabel: "Follow Project",
            unfollowLabel: "Unfollow Project"
        ) {
            Task {
                await followViewModel.toggleFollow(project: project)
            }
        }
        // The toolbar would otherwise squeeze it into two lines.
        // Capped, like the bar's own items, so it stays on the bar.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .fixedSize()
        .accessibilityIdentifier("project-follow-action")
    }

    // MARK: - Sections

    private var sectionTabs: some View {

        // Large text puts the menu under the tabs.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xs))

        return layout {
            tabButtons
            // Kept in place on other tabs, so the tabs never resize.
            filterMenu
                .opacity(selectedTab == .timeline ? 1 : 0)
                .disabled(selectedTab != .timeline)
                .accessibilityHidden(selectedTab != .timeline)
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(RawdeaPalette.divider)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
        .padding(.trailing, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.sm)
    }

    /// The kinds and, after a first cycle, the cycles to show.
    private var filterMenu: some View {

        let title = ProjectTimeline.filterLabel(
            kind: kindFilter,
            cycle: cycleChoice,
            current: current.cycleNumber
        )

        return Menu {
            Picker("Show", selection: $kindFilter) {
                Text("All").tag(PostKind?.none)
                ForEach([PostKind.question, .progress, .decision, .note], id: \.self) { kind in
                    Text(kind.filterTitle).tag(Optional(kind))
                }
            }
            .pickerStyle(.inline)

            if current.cycleNumber > 1 {
                Picker("Cycle", selection: $cycleChoice) {
                    ForEach(cycleChoices, id: \.self) { choice in
                        Text(choice.title(current: current.cycleNumber)).tag(choice)
                    }
                }
                .pickerStyle(.inline)
            }
        } label: {
            Text("\(title) \(Image(systemName: "chevron.down"))")
                .font(RawdeaTypography.metadata.weight(.semibold))
                .foregroundStyle(RawdeaPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(
                    width: dynamicTypeSize.isAccessibilitySize ? nil : filterWidth,
                    alignment: .trailing
                )
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Filter")
        .accessibilityValue(title == "Filter" ? "All" : title)
        .accessibilityIdentifier("project-filter")
    }

    private var tabButtons: some View {

        HStack(spacing: 0) {
            ForEach(ProjectSection.allCases, id: \.self) { item in
                let isSelected = selectedTab == item

                Button {
                    show(item)
                } label: {
                    Text(item.rawValue)
                        .font(RawdeaTypography.authorName)
                        .foregroundStyle(isSelected ? RawdeaPalette.primaryText : RawdeaPalette.secondaryText)
                        // The colour swaps at once; only the
                        // underline moves.
                        .animation(nil, value: selectedTab)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, minHeight: RawdeaSpacing.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RawdeaSteadyButtonStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        // One underline that is never removed, so it only slides.
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                let count = CGFloat(ProjectSection.allCases.count)
                let index = CGFloat(ProjectSection.allCases.firstIndex(of: selectedTab) ?? 0)

                Rectangle()
                    .fill(RawdeaPalette.accent)
                    .frame(width: proxy.size.width / count, height: 2)
                    .offset(x: proxy.size.width / count * index, y: proxy.size.height - 2)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // The rows fade out, change without moving, and fade back in.
    private func show(_ item: ProjectSection) {

        guard item != selectedTab else { return }

        guard !reduceMotion else {
            selectedTab = item
            section = item
            return
        }

        withAnimation(.snappy(duration: 0.3)) {
            selectedTab = item
        }
        withAnimation(.easeOut(duration: 0.1)) {
            sectionOpacity = 0
        } completion: {
            // The latest tap wins when they come quickly.
            section = selectedTab
            withAnimation(.easeIn(duration: 0.2)) {
                sectionOpacity = 1
            }
        }
    }

    @ViewBuilder
    private var peopleRows: some View {

        if let ownerProfile {
            personRow(
                id: ownerProfile.id,
                name: ownerProfile.username,
                displayName: ownerName,
                avatarUrl: ownerProfile.avatarUrl,
                detail: "Owner"
            )
            .timelineListRow()
        }

        ForEach(contributors) { member in
            personRow(
                id: member.userId,
                name: member.person?.username ?? "Contributor",
                displayName: member.person?.displayName,
                avatarUrl: member.person?.avatarUrl,
                detail: "Contributor"
            )
            .timelineListRow()
        }

        if let followers {

            Text(followViewModel.followerCount == 1
                 ? "1 follower"
                 : "\(followViewModel.followerCount) followers")
                .font(RawdeaTypography.secondary.weight(.medium))
                .foregroundStyle(RawdeaPalette.secondaryText)
                .padding(.horizontal, RawdeaSpacing.feedInset)
                .padding(.vertical, RawdeaSpacing.xs)
                .timelineListRow()

            ForEach(followers, id: \.id) { person in
                personRow(
                    id: person.id,
                    name: person.username,
                    displayName: person.displayName,
                    avatarUrl: person.avatarUrl,
                    detail: person.displayName
                )
                .timelineListRow()
            }

        } else {

            RawdeaLoadingIndicator("Loading people...")
                .frame(maxWidth: .infinity)
                .padding(.vertical, RawdeaSpacing.lg)
                .timelineListRow()
        }
    }

    private func personRow(
        id: UUID,
        name: String,
        displayName: String? = nil,
        avatarUrl: String? = nil,
        detail: String
    ) -> some View {

        Button {
            openPostRoute?(.author(id))
        } label: {
            HStack(spacing: RawdeaSpacing.sm) {
                RawdeaInitialAvatar(name: name, colorName: displayName, url: avatarUrl)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                        .font(RawdeaTypography.authorName)
                        .foregroundStyle(RawdeaPalette.primaryText)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(RawdeaTypography.metadata)
                            .foregroundStyle(RawdeaPalette.secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, RawdeaSpacing.feedInset)
            .padding(.vertical, RawdeaSpacing.xs)
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens profile")
    }

    // MARK: - Project posts

    private var projectPosts: some View {

        List {

            // The header now scrolls with the
            // remaining Project content.

            projectHeader
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(
                RawdeaPalette.canvas
            )

            sectionTabs
                .timelineListRow()

            Group {
                // About the current cycle, so not above an earlier one.
                if section == .timeline &&
                    cycleChoice.numbers(current: current.cycleNumber).contains(current.cycleNumber) &&
                    (current.cycleNumber > 1 || showsShippedCredit || showsCycleControls) {
                    timelineContext
                        .timelineListRow()
                }

                if section == .people {

                    peopleRows

                } else if section == .about {

                    // Left empty for now.
                    EmptyView()

                // MARK: - Loading

                } else if viewModel.isLoading &&
                   viewModel.posts.isEmpty {

                    RawdeaLoadingIndicator("Loading posts...")
                        .frame(maxWidth: .infinity)
                        .padding(
                            .vertical,
                            RawdeaSpacing.xl
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            RawdeaPalette.canvas
                        )

                // MARK: - Initial error

                } else if let error =
                    viewModel.errorMessage,
                    viewModel.posts.isEmpty {

                    RawdeaEmptyState(
                        symbol: "exclamationmark.circle",
                        title: "Couldn't load posts",
                        message: error,
                        actionTitle: "Try Again"
                    ) {

                        Task {

                            await viewModel.loadPosts(
                                projectId: project.id
                            )
                        }
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(
                        RawdeaPalette.canvas
                    )

                // MARK: - Empty Project

                } else if viewModel.posts.isEmpty {

                    RawdeaEmptyState(
                        symbol: "text.bubble",
                        title: isOwner ? "An unfinished beginning" : "No posts yet",
                        message:
                            isOwner
                            ? "Write a post and choose this Project, or move an existing post here."
                            : "Posts shared in this Project will appear here.",
                        actionTitle: isOwner && createPostInProject != nil ? "Write a Post" : nil,
                        action: isOwner ? { createPostInProject?(project) } : nil
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(
                        RawdeaPalette.canvas
                    )

                // MARK: - Timeline

                } else {

                    if shownSections.allSatisfy(\.groups.isEmpty) {

                        Text("Nothing here yet.")
                            .font(RawdeaTypography.secondary)
                            .foregroundStyle(RawdeaPalette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, RawdeaSpacing.lg)
                            .timelineListRow()
                    }

                    ForEach(shownSections) { cycle in

                        // Where an earlier cycle ended.
                        if cycle.number < current.cycleNumber && cycleChoice == .all {
                            cycleDivider(cycle.number)
                                .timelineListRow()
                        }

                        ForEach(cycle.groups) { group in

                            // A filtered list is not a history, so it
                            // drops the stage headings.
                            if kindFilter == nil {
                                groupHeader(group.stage, range: range(of: group, in: cycle))
                                    .timelineListRow()
                            }

                            ForEach(group.items) { item in
                                timelineRow(item)
                                    .timelineListRow()
                            }
                        }
                    }

                    if cycleChoice == .current && current.cycleNumber > 1 {
                        cycleDivider(current.cycleNumber - 1)
                            .timelineListRow()
                    }

                    if let error = viewModel.errorMessage {

                        VStack(
                            alignment: .leading,
                            spacing: RawdeaSpacing.xs
                        ) {

                            RawdeaInlineError(
                                message:
                                    "Couldn't refresh posts. \(error)"
                            )

                            Button("Try Again") {

                                Task {

                                    await viewModel.loadPosts(
                                        projectId: project.id
                                    )
                                }
                            }
                            .frame(
                                minHeight:
                                    RawdeaSpacing.minimumTouchTarget
                            )
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            RawdeaPalette.canvas
                        )
                    }
                }
            }
            .opacity(sectionOpacity)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(RawdeaPalette.canvas)

        .rawdeaRefreshable {

            await viewModel.loadPosts(
                projectId: project.id
            )
            await loadStageEvents()
        }
    }

    // MARK: - Timeline

    private var shownSections: [CycleSection] {
        cycleChoice.numbers(current: current.cycleNumber).map { number in
            let events = stageEvents.filter { $0.cycleNumber == number }
            // A finished cycle ended where its last move left it.
            let endStage = number == current.cycleNumber
                ? current.stage
                : events.max { $0.createdAt < $1.createdAt }?.toStage ?? .shipped
            return CycleSection(
                number: number,
                startedAt: events.first { $0.startsCycle == true }?.createdAt
                    ?? current.createdAt,
                groups: ProjectTimeline.groups(
                    posts: viewModel.posts.filter {
                        $0.cycleNumber == number &&
                        (kindFilter == nil || $0.kind == kindFilter)
                    },
                    events: kindFilter == nil ? events : [],
                    currentStage: endStage
                )
            )
        }
    }

    private var cycleChoices: [CycleChoice] {
        [.all, .current] +
            (1..<current.cycleNumber).reversed().map { .past($0) }
    }

    private func recap(of number: Int) -> CycleRecap {
        CycleRecap(
            number: number,
            projectStartedAt: current.createdAt,
            posts: viewModel.posts,
            events: stageEvents
        )
    }

    private func cycleDivider(_ number: Int) -> some View {

        let shipped = recap(of: number).shippedAt.map {
            " shipped \($0.formatted(.dateTime.day().month(.abbreviated).year()))"
        } ?? ""

        return Button {
            recap = recap(of: number)
        } label: {
            Text("Cycle \(number)\(shipped) · View recap")
                .font(RawdeaTypography.metadata.weight(.semibold))
                .foregroundStyle(RawdeaPalette.primaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    maxWidth: .infinity,
                    minHeight: RawdeaSpacing.minimumTouchTarget,
                    alignment: .leading
                )
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(RawdeaPalette.divider)
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.sm)
    }

    /// "since 3 Nov" for the current stage, "Sep 2026 to 3 Nov" before.
    private func range(
        of group: ProjectTimeline.Group,
        in cycle: CycleSection
    ) -> String {
        let all = cycle.groups
        guard let index = all.firstIndex(where: { $0.id == group.id }) else {
            return ""
        }
        func day(_ date: Date) -> String {
            date.formatted(.dateTime.day().month(.abbreviated))
        }
        let start = group.startedAt ?? cycle.startedAt
        if index == 0 && cycle.number == current.cycleNumber {
            return "since \(day(start))"
        }
        // A finished cycle's newest group has no later move.
        guard index > 0, let end = all[index - 1].startedAt else {
            return day(start)
        }
        return "\(day(start)) to \(day(end))"
    }

    private func groupHeader(_ stage: ProjectStage, range: String) -> some View {

        // Large text stacks the two so neither splits mid-word.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RawdeaSpacing.xxs))
            : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xs))

        return layout {
            Text(stage.title)
                .font(RawdeaTypography.metadata.weight(.semibold))
                .foregroundStyle(RawdeaPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text(range)
                .font(RawdeaTypography.metadata)
                .foregroundStyle(RawdeaPalette.secondaryText)
            Rectangle()
                .fill(RawdeaPalette.divider)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.sm)
        .padding(.bottom, RawdeaSpacing.xxs)
    }

    @ViewBuilder
    private func timelineRow(_ item: ProjectTimeline.Item) -> some View {

        switch item {

        case .post(let post):
            RawdeaTimelineRow(
                date: post.createdAt,
                isStageChange: false,
                isNew: seenBefore.map { post.createdAt > $0 } ?? false
            ) {
                PostRowView(
                    post: post,
                    currentUserId: currentUserId,
                    onEdit: {
                        selectedPostForEditing = post
                    },
                    onDelete: {
                        Task {
                            await viewModel.deletePost(postId: post.id)
                        }
                    },
                    onMove: {
                        selectedPostForMoving = post
                    },
                    onHide: {
                        Task {
                            await viewModel.setPostHidden(
                                postId: post.id,
                                hidden: !post.isHidden
                            )
                        }
                    },
                    showsProjectLink: false,
                    isTimeline: true
                )
            }

        case .stageChange(let event):
            RawdeaTimelineRow(date: event.createdAt, isStageChange: true) {
                RawdeaStageMarker(text: event.marker)
                    .padding(.bottom, RawdeaSpacing.sm)
            }
        }
    }

}

// MARK: - Timeline row

/// The date and rail beside a timeline entry. Large text moves
/// the date above and drops the rail.
private struct RawdeaTimelineRow<Content: View>: View {

    let date: Date
    let isStageChange: Bool
    var isNew = false
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .footnote)
    private var dateWidth = RawdeaSpacing.minimumTouchTarget

    private var dateText: some View {
        Text(date.formatted(.dateTime.day().month(.abbreviated)))
            .font(RawdeaTypography.metadata)
            .foregroundStyle(RawdeaPalette.secondaryText)
    }

    var body: some View {

        Group {
            if dynamicTypeSize.isAccessibilitySize {

                VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
                    dateText
                    content
                }

            } else {

                HStack(alignment: .top, spacing: RawdeaSpacing.sm) {

                    dateText
                        .multilineTextAlignment(.trailing)
                        .frame(width: dateWidth, alignment: .trailing)

                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, RawdeaSpacing.lg)
                        .overlay(alignment: .topLeading) { rail }
                }
            }
        }
        .padding(.horizontal, RawdeaSpacing.feedInset)
        .padding(.top, RawdeaSpacing.xs)
    }

    private var rail: some View {

        ZStack(alignment: .top) {
            Rectangle()
                .fill(RawdeaPalette.divider)
                .frame(width: 1)
            Circle()
                .fill(isStageChange
                    ? RawdeaPalette.primaryText
                    : isNew ? RawdeaPalette.activityRed : RawdeaPalette.canvas)
                .overlay {
                    Circle().strokeBorder(
                        isStageChange
                            ? RawdeaPalette.primaryText
                            : isNew ? RawdeaPalette.activityRed : RawdeaPalette.secondaryText,
                        lineWidth: 1.5
                    )
                }
                .frame(width: RawdeaSpacing.xs + 1, height: RawdeaSpacing.xs + 1)
                .padding(.top, RawdeaSpacing.xxs)
        }
        .frame(width: RawdeaSpacing.xs + 1)
        .padding(.bottom, -RawdeaSpacing.xs)
        .accessibilityHidden(true)
    }
}

private struct CycleSection: Identifiable {
    let number: Int
    let startedAt: Date
    let groups: [ProjectTimeline.Group]
    var id: Int { number }
}

/// A tab does not dim while pressed, which reads as a flicker.
private struct RawdeaSteadyButtonStyle: ButtonStyle {

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

private enum ProjectSection: String, CaseIterable {
    case timeline = "Timeline"
    case people = "People"
    case about = "About"
}

private extension View {

    func timelineListRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(RawdeaPalette.canvas)
    }
}
