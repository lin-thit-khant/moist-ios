//
//  RawdeaProfileProjects.swift
//  Rawdea
//

import SwiftUI

/// What a profile shows of someone's Projects: two in a row on the
/// profile, everything on the all-Projects screen.
struct ProfileProjectList {

    let active: [Project]
    let archived: [Project]
    /// Nil until loaded.
    let contributed: [ContributedProject]?

    init(projects: [Project], contributed: [ContributedProject]?, isOwn: Bool) {
        active = projects
            .filter { !$0.isArchived && (isOwn || !$0.isHidden) }
            .sorted { first, second in
                if first.isPinned != second.isPinned {
                    return first.isPinned
                }
                return first.createdAt > second.createdAt
            }
        // Only the owner sees archived Projects.
        archived = isOwn ? projects.filter(\.isArchived) : []
        self.contributed = contributed
    }

    var row: [Project] { Array(active.prefix(2)) }

    /// Known to be empty, contributions included.
    var hasNothing: Bool {
        active.isEmpty && archived.isEmpty && contributed?.isEmpty == true
    }

    /// The label of the chip that opens everything, or nil when the
    /// row already shows all there is.
    func moreTitle(didContributionsFail: Bool) -> String? {
        let more = active.count - row.count + archived.count + (contributed?.count ?? 0)
        // The count is unknown, so keep a way in.
        if didContributionsFail && contributed == nil { return "All Projects" }
        guard more > 0 else { return nil }
        let noun = more == 1 ? "Project" : "Projects"
        return row.isEmpty ? "\(more) \(noun)" : "+\(more) \(noun)"
    }
}

// MARK: - Row

/// One line: the first two Projects, then a way to the rest.
struct RawdeaProfileProjectRow: View {

    let userId: UUID
    let isOwn: Bool
    let list: ProfileProjectList
    let didContributionsFail: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute

    var body: some View {
        let more = list.moreTitle(didContributionsFail: didContributionsFail)

        if !list.row.isEmpty || more != nil {
            let isLarge = dynamicTypeSize.isAccessibilitySize
            let layout = isLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: RawdeaSpacing.xs))

            layout {
                ForEach(list.row) { project in
                    RawdeaChip(
                        title: project.isHidden ? " · Hidden" : "",
                        projectName: project.name,
                        isSelected: false
                    ) {
                        openPostRoute?(.project(project.id))
                    }
                    .accessibilityHint("Opens Project")
                }

                if let more {
                    RawdeaChip(title: more, isSelected: false) {
                        openPostRoute?(.profileProjects(userId: userId, isOwn: isOwn))
                    }
                    .fixedSize(horizontal: !isLarge, vertical: false)
                    .accessibilityHint("Opens all Projects")
                }
            }
            .lineLimit(isLarge ? nil : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - All Projects

/// Every Project on a profile, then the ones its owner helped with.
struct ProfileProjectsView: View {

    let userId: UUID
    let isOwn: Bool

    @StateObject private var projectsViewModel = ProjectsViewModel()
    @State private var contributed: [ContributedProject]?
    @State private var didContributionsFail = false
    @State private var hasLoaded = false

    @Environment(\.rawdeaOpenPostRoute) private var openPostRoute

    private var list: ProfileProjectList {
        ProfileProjectList(
            projects: projectsViewModel.projects,
            contributed: contributed,
            isOwn: isOwn
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RawdeaSpacing.md) {
                if !hasLoaded {
                    RawdeaLoadingIndicator("Loading Projects...")
                        .frame(maxWidth: .infinity)
                } else {
                    if projectsViewModel.errorMessage != nil {
                        failure("Couldn't load Projects.")
                    }

                    ForEach(list.active + list.archived, content: row)

                    if let contributed, !contributed.isEmpty {
                        ContributedToSection(projects: contributed)
                    }

                    if didContributionsFail {
                        failure("Couldn't load contributions.")
                    }

                    if list.hasNothing && projectsViewModel.errorMessage == nil {
                        Text("No Projects yet.")
                            .font(RawdeaTypography.secondary)
                            .foregroundStyle(RawdeaPalette.secondaryText)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(RawdeaSpacing.screenInset)
        }
        .background(RawdeaPalette.canvas.ignoresSafeArea())
        .navigationTitle("Projects")
        .navigationBarTitleDisplayMode(.inline)
        // Runs again on return, so a renamed or archived Project is current.
        .task { await load() }
        .rawdeaRefreshable { await load() }
    }

    private func row(_ project: Project) -> some View {
        Button {
            openPostRoute?(.project(project.id))
        } label: {
            HStack(spacing: RawdeaSpacing.sm) {
                RawdeaProjectAvatar(name: project.name)
                VStack(alignment: .leading, spacing: 0) {
                    Text(project.name)
                        .font(RawdeaTypography.projectName)
                        .foregroundStyle(RawdeaPalette.link)
                    Text(project.isArchived ? "Archived" : project.isHidden ? "Hidden" : project.stage.title)
                        .font(RawdeaTypography.metadata)
                        .foregroundStyle(RawdeaPalette.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Project")
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RawdeaInlineError(message: message)
            Button("Try Again") {
                Task { await load() }
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        }
    }

    private func load() async {
        await projectsViewModel.loadProjects(userId: userId)
        do {
            contributed = try await CollaborationService()
                .fetchContributedTo(userId: userId)
            didContributionsFail = false
        } catch {
            guard !Task.isCancelled else { return }
            didContributionsFail = true
        }
        hasLoaded = true
    }
}
