//
//  RawdeaMainTabView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 21/11/2569 BE.
//

import SwiftUI

// MARK: - Main destinations

enum RawdeaTab: Hashable {

    case home
    case explore
    case create
    case activity
    case profile
}

// MARK: - Signed-in app navigation

struct RawdeaMainTabView: View {

    @ObservedObject var authViewModel: AuthViewModel
    let userId: UUID

    // Shared feed state.
    // Home and successful Compose publication use
    // the same existing feed view model.
    @StateObject private var feedViewModel =
        FeedViewModel()

    // Shared notification state.
    // The Activity screen and its badge use
    // the same existing notification view model.
    @StateObject private var notificationsViewModel =
        NotificationsViewModel()

    // The actual selected destination.
    // .create is never stored as the selection.
    @State private var selectedTab: RawdeaTab = .home

    @State private var isMenuOpen = false
    // A menu choice, opened by the Home stack.
    @State private var menuRoute: RawdeaPostRoute?

    @State private var pendingPublishedPostID: UUID?
    @State private var publishedPostID: UUID?

    // One value per Compose presentation, so the
    // sheet always opens with the chosen Project.
    @State private var composeRequest: ComposeRequest?

    @Environment(\.scenePhase)
    private var scenePhase

    @Environment(\.colorScheme)
    private var colorScheme

    // Each increase returns that tab to its first screen.
    @State private var rootRequests: [RawdeaTab: Int] = [:]

    // MARK: - Selection interception

    private var tabSelection: Binding<RawdeaTab> {

        Binding(
            get: {
                selectedTab
            },
            set: { requestedTab in

                if requestedTab == .create {

                    guard composeRequest == nil else {
                        return
                    }

                    composeRequest = ComposeRequest(project: nil)
                    return
                }

                if requestedTab == selectedTab {
                    rootRequests[requestedTab, default: 0] += 1
                }

                selectedTab = requestedTab
            }
        )
    }

    // MARK: - Body

    var body: some View {

        RawdeaSideMenuContainer(
            isOpen: $isMenuOpen,
            onSelect: { menuRoute = $0 }
        ) {

            // The system tab bar: Liquid Glass on iOS 26 and later.
            TabView(selection: tabSelection) {

                // HOME

                RawdeaPostNavigationStack(rootRequest: rootRequests[.home, default: 0]) {

                    HomeView(
                        feedViewModel: feedViewModel,
                        publishedPostID: $publishedPostID,
                        menuRoute: $menuRoute,
                        pendingPublishedPostID: pendingPublishedPostID,
                        onCreatePost: {
                            composeRequest = ComposeRequest(project: nil)
                        }
                    )
                }
                .tint(RawdeaPalette.primaryText)
                .tabItem { tabIcon("house", "Home", .home) }
                .tag(RawdeaTab.home)

                // EXPLORE

                RawdeaPostNavigationStack(rootRequest: rootRequests[.explore, default: 0]) {

                    DiscoveryView()
                }
                .tint(RawdeaPalette.primaryText)
                .tabItem { tabIcon("magnifyingglass", "Explore", .explore, filled: "magnifyingglass") }
                .tag(RawdeaTab.explore)

                // CREATE ACTION
                //
                // This is a placeholder destination.
                // The selection binding intercepts taps
                // and opens Compose instead.
                //
                // It must not become selected.

                Color.clear
                    .tabItem { tabIcon("plus.square", "Create", .create) }
                    .tag(RawdeaTab.create)

                // ACTIVITY

                RawdeaPostNavigationStack(rootRequest: rootRequests[.activity, default: 0]) {

                    NotificationsView(
                        viewModel: notificationsViewModel
                    )
                }
                .tint(RawdeaPalette.primaryText)
                .tabItem {
                    if notificationsViewModel.unreadCount > 0 {
                        unreadActivityIcon
                    } else {
                        tabIcon("bell", "Activity", .activity)
                    }
                }
                .tag(RawdeaTab.activity)
            
                // PROFILE

                RawdeaPostNavigationStack(rootRequest: rootRequests[.profile, default: 0]) {

                    ProfileView(
                        isSelected: selectedTab == .profile
                    )
                }
                .tint(RawdeaPalette.primaryText)
                .tabItem { tabIcon("person", "Profile", .profile) }
                .tag(RawdeaTab.profile)
            }
            .tint(RawdeaPalette.primaryText)
        }
        .environmentObject(authViewModel)
        .environment(\.rawdeaOpenMenu, { isMenuOpen = true })
        .environment(\.rawdeaOpenExplore, { selectedTab = .explore })
        .environment(\.rawdeaCreatePost, { composeRequest = ComposeRequest(project: nil) })
        .environment(\.rawdeaCreatePostInProject, { project in
            composeRequest = ComposeRequest(project: project)
        })
        .tint(RawdeaPalette.primaryText)

        // MARK: - Compose presentation

        .sheet(item: $composeRequest, onDismiss: showPublicationConfirmation) { request in

            CreatePostView(userId: userId, initialProject: request.project) { publishedPost in

                // The existing CreatePostView calls
                // this callback only after its
                // publication request succeeds.

                handlePublishedPost(publishedPost)
            }
        }

        // MARK: - Badge refresh

        .task {
            await notificationsViewModel
                .refreshUnreadCount()
        }

        .onChange(of: scenePhase) { _, phase in

            guard phase == .active else {
                return
            }

            Task {
                await notificationsViewModel
                    .refreshUnreadCount()
            }
        }

        // Refresh the badge whenever Activity
        // has been visited and we return to a
        // different tab.
        .onChange(of: selectedTab) { oldTab, newTab in

            guard oldTab == .activity,
                  newTab != .activity else {
                return
            }

            Task {
                await notificationsViewModel
                    .refreshUnreadCount()
            }
        }
    }

    // MARK: - Tab icons

    /// An outline, filled only on the selected tab. The tab bar would
    /// otherwise fill every symbol. `filled` names the selected symbol
    /// where there is no ".fill" one.
    private func tabIcon(
        _ symbol: String,
        _ title: String,
        _ tab: RawdeaTab,
        filled: String? = nil
    ) -> some View {
        Image(systemName: selectedTab == tab ? filled ?? "\(symbol).fill" : symbol)
            .environment(\.symbolVariants, .none)
            .accessibilityLabel(title)
    }

    // The system badge is much larger than a dot, and the badged
    // bell symbol puts its dot on the bell, so the dot is drawn
    // beside it.
    private var unreadActivityIcon: some View {
        Image(uiImage: Self.unreadBell(
            filled: selectedTab == .activity,
            style: colorScheme == .dark ? .dark : .light
        ))
        .accessibilityLabel("Activity, unread")
    }

    /// The bell with a red dot beside its top corner. Original
    /// colors keep the dot red, so the appearance is passed in.
    static func unreadBell(
        filled: Bool,
        style: UIUserInterfaceStyle
    ) -> UIImage {
        let dot: CGFloat = 6
        let symbol = UIImage(
            systemName: filled ? "bell.fill" : "bell",
            withConfiguration: UIImage.SymbolConfiguration(
                pointSize: 17, weight: .medium, scale: .large
            )
        ) ?? UIImage()
        let size = symbol.size
        let traits = UITraitCollection(userInterfaceStyle: style)

        return UIGraphicsImageRenderer(size: size).image { _ in
            symbol
                .withTintColor(UIColor.label.resolvedColor(with: traits))
                .draw(at: .zero)
            UIColor.systemRed.resolvedColor(with: traits).setFill()
            // Close to the bell's shoulder without touching it.
            UIBezierPath(ovalIn: CGRect(
                x: size.width - dot - 1, y: 1, width: dot, height: dot
            )).fill()
        }
        .withRenderingMode(.alwaysOriginal)
    }

    // MARK: - Successful publication

    private func handlePublishedPost(_ post: Post) {

        // Preserve the old behavior of inserting
        // the published post immediately.
        feedViewModel.addPost(post)

        pendingPublishedPostID = post.id

        // Return to the top of Home.
        rootRequests[.home, default: 0] += 1
        selectedTab = .home
    }

    private func showPublicationConfirmation() {
        guard let pendingPublishedPostID else { return }
        publishedPostID = pendingPublishedPostID
        self.pendingPublishedPostID = nil
    }
}

private struct ComposeRequest: Identifiable {
    let id = UUID()
    let project: Project?
}
