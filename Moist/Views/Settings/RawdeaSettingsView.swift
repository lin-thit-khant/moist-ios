//
//  RawdeaSettingsView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 24/11/2569 BE.
//

import Supabase
import SwiftUI

struct RawdeaSettingsView: View {

    @EnvironmentObject private var authViewModel:
        AuthViewModel

    @State private var showLogoutConfirmation = false
    @State private var logoutError: String?

    @State private var email: String?
    // Nil until loaded, so "None" is never a guess.
    @State private var blockedCount: Int?
    // Nil until checked. The server still authorizes every moderation call.
    @State private var isModerator: Bool?

    // Nil until loaded, so a toggle never shows a guess.
    @State private var preferences: NotificationPreferences?
    @State private var isSavingPreferences = false
    @State private var preferencesError: String?

    private let notificationService = NotificationService()

    // For "Edit profile", which needs the loaded profile.
    @StateObject private var profileViewModel = ProfileViewModel()

    private var appVersion: String {

        let version = Bundle.main.object(
            forInfoDictionaryKey:
                "CFBundleShortVersionString"
        ) as? String ?? "Unknown"

        if let build = Bundle.main.object(
            forInfoDictionaryKey:
                "CFBundleVersion"
        ) as? String {

            return "\(version) (\(build))"
        }

        return version
    }

    // MARK: - Body

    var body: some View {

        List {

            accountSection

            notificationsSection

            safetySection

            if isModerator == true {
                moderationSection
            }

            aboutSection

            signOutSection

            versionFooter

        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(
            RawdeaPalette.canvas
                .ignoresSafeArea()
        )
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)

        .disabled(authViewModel.isLoading)

        .task {

            email = try? await SupabaseManager
                .client.auth.session.user.email

            await loadPreferences()
        }
        // Runs again on the way back from Edit profile.
        .task { await profileViewModel.loadProfile() }
        .task {
            guard isModerator == nil else { return }
            do {
                isModerator = try await ModerationService().isModerator()
            } catch is CancellationError {
                return
            } catch {
                isModerator = false
            }
        }
        .onAppear {
            Task {
                blockedCount = try? await BlockService()
                    .fetchBlockedUsers()
                    .count
            }
        }

        // MARK: - Log out confirmation

        .confirmationDialog(
            "Log out of Rawdea?",
            isPresented:
                $showLogoutConfirmation,
            titleVisibility: .visible
        ) {

            Button(
                "Log Out",
                role: .destructive
            ) {

                Task {

                    await logOut()
                }
            }

            Button(
                "Cancel",
                role: .cancel
            ) { }

        } message: {

            Text(
                "Your account and posts will remain available when you sign in again."
            )
        }

        // MARK: - Logout failure

        .alert(
            "Couldn't log out",
            isPresented: Binding(
                get: {

                    logoutError != nil
                },
                set: { presented in

                    if !presented {

                        logoutError = nil
                    }
                }
            )
        ) {

            Button("OK", role: .cancel) {

                logoutError = nil
            }

        } message: {

            Text(logoutError ?? "")
        }
    }

    // MARK: - Safety

    private var safetySection: some View {

        Section("Safety") {

            NavigationLink {

                BlockedUsersView()
                    .rawdeaFlatBackButton()

            } label: {

                iconRow("nosign", "Blocked accounts", value: blockedCount.map {
                    $0 == 0 ? "None" : "\($0)"
                })
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )

            NavigationLink {

                SafetyInformationView()
                    .rawdeaFlatBackButton()

            } label: {

                iconRow("book", "Community guidelines")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )

            NavigationLink {

                SafetyCenterView()
                    .rawdeaFlatBackButton()

            } label: {

                iconRow("flag", "Report a problem")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )
        }
    }

    // MARK: - Moderation

    private var moderationSection: some View {

        Section("Moderation") {

            NavigationLink {

                ModerationQueueView()
                    .rawdeaFlatBackButton()

            } label: {

                iconRow("shield", "Reports")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )

            NavigationLink {

                ModerationSafetyInboxView()
                    .rawdeaFlatBackButton()

            } label: {

                iconRow("tray", "Safety inbox")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )
        }
    }

    // MARK: - Account

    private var accountSection: some View {

        Section("Account") {

            NavigationLink {

                if let profile = profileViewModel.profile {
                    EditProfileView(
                        viewModel: profileViewModel,
                        profile: profile
                    )
                }

            } label: {

                iconRow("person", "Edit profile")
            }
            .disabled(profileViewModel.profile == nil)
            .listRowBackground(
                RawdeaPalette.canvas
            )

            if profileViewModel.profile == nil &&
                profileViewModel.errorMessage != nil {

                Button("Couldn't load your profile. Retry") {
                    Task { await profileViewModel.loadProfile() }
                }
                .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                .listRowBackground(RawdeaPalette.canvas)
            }

            iconRow("envelope", "Email", value: email ?? "\u{2014}")
                .textSelection(.enabled)
                .accessibilityElement(children: .combine)
                .listRowBackground(
                    RawdeaPalette.canvas
                )

            NavigationLink {

                ChangePasswordView()

            } label: {

                iconRow("key", "Password")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )
        }
    }

    // MARK: - Notifications

    private var notificationsSection: some View {

        Section("Notifications") {

            if preferences != nil {

                preferenceToggle(
                    "Answers",
                    detail: "When someone answers your question or picks your answer",
                    value: \.answers
                )

                preferenceToggle(
                    "Stage changes",
                    detail: "When a Project you follow moves stage",
                    value: \.stageChanges
                )

                preferenceToggle(
                    "Boosts",
                    detail: "When someone boosts your post",
                    value: \.likes
                )

                preferenceToggle(
                    "Suggestions",
                    detail: "New suggestions for your Projects, and answers to yours",
                    value: \.suggestions
                )

                preferenceToggle(
                    "Credit and cycles",
                    detail: "When you're credited, or a Project you helped starts a new cycle",
                    value: \.collaboration
                )

            } else if preferencesError == nil {

                RawdeaLoadingIndicator("Loading notification settings...")
                    .listRowBackground(RawdeaPalette.canvas)
            }

            if let preferencesError {

                VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {

                    RawdeaInlineError(message: preferencesError)

                    if preferences == nil {
                        Button("Retry") {
                            Task { await loadPreferences() }
                        }
                        .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
                    }
                }
                .listRowBackground(RawdeaPalette.canvas)
            }
        }
    }

    private func preferenceToggle(
        _ title: String,
        detail: String,
        value: WritableKeyPath<NotificationPreferences, Bool>
    ) -> some View {

        Toggle(
            isOn: Binding(
                get: { preferences?[keyPath: value] ?? true },
                set: { isOn in
                    Task { await savePreference(value, isOn: isOn) }
                }
            )
        ) {
            VStack(alignment: .leading, spacing: RawdeaSpacing.xxs) {
                Text(title)
                    .font(RawdeaTypography.body)
                    .foregroundStyle(RawdeaPalette.primaryText)
                Text(detail)
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // The standard switch green; a monochrome track would hide
        // the knob in Dark Mode.
        .tint(.green)
        .disabled(isSavingPreferences)
        .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        .listRowBackground(RawdeaPalette.canvas)
    }

    @MainActor
    private func loadPreferences() async {

        preferencesError = nil

        do {
            preferences = try await notificationService.fetchPreferences()
        } catch is CancellationError {
            return
        } catch {
            preferencesError = "Couldn't load notification settings."
        }
    }

    // The switch moves only after the server accepts the change.
    @MainActor
    private func savePreference(
        _ value: WritableKeyPath<NotificationPreferences, Bool>,
        isOn: Bool
    ) async {

        guard var changed = preferences, !isSavingPreferences else {
            return
        }

        changed[keyPath: value] = isOn
        isSavingPreferences = true
        preferencesError = nil

        defer { isSavingPreferences = false }

        do {
            try await notificationService.savePreferences(changed)
            preferences = changed
        } catch {
            preferencesError = "Couldn't save that setting. Try again."
        }
    }

    // MARK: - Log out and delete

    private var signOutSection: some View {

        Section {

            Button(role: .destructive) {

                showLogoutConfirmation = true

            } label: {

                HStack(
                    spacing: RawdeaSpacing.sm
                ) {

                    destructiveRow("Log out")

                    if authViewModel.isLoading {

                        ProgressView()
                            .accessibilityHidden(true)
                    }
                }
            }
            .disabled(authViewModel.isLoading)
            .listRowBackground(
                RawdeaPalette.canvas
            )

            NavigationLink {

                DeleteAccountView()

            } label: {

                destructiveRow("Delete account")
            }
            .listRowBackground(
                RawdeaPalette.canvas
            )
            .accessibilityHint(
                "Opens permanent account deletion"
            )
        }
    }

    // MARK: - About

    private var aboutSection: some View {

        Section("About") {

            if let url = configuredHTTPSURL(
                RawdeaPublicContact.privacyPolicyURL
            ) {
                externalRow("lock", "Privacy policy", url: url)
            }

            if let url = configuredHTTPSURL(
                RawdeaPublicContact.termsURL
            ) {
                externalRow("doc.text", "Terms of use", url: url)
            }

            if !RawdeaPublicContact.email.isEmpty,
               let url = URL(string: "mailto:\(RawdeaPublicContact.email)") {
                externalRow("questionmark.circle", "Contact support", url: url)
            }
        }
    }

    private var versionFooter: some View {

        Text("Rawdea \(appVersion)")
            .font(RawdeaTypography.metadata)
            .foregroundStyle(RawdeaPalette.secondaryText)
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)
            .listRowBackground(RawdeaPalette.canvas)
    }

    // MARK: - Reusable settings rows

    private func iconRow(
        _ symbol: String,
        _ title: String,
        value: String? = nil
    ) -> some View {

        HStack(spacing: RawdeaSpacing.sm) {

            Image(systemName: symbol)
                .font(RawdeaTypography.body)
                .frame(width: 24)
                .accessibilityHidden(true)

            Text(title)
                .font(RawdeaTypography.body)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: RawdeaSpacing.xs)

            if let value {
                Text(value)
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .foregroundStyle(RawdeaPalette.primaryText)
        .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
        .contentShape(Rectangle())
    }

    private func externalRow(
        _ symbol: String,
        _ title: String,
        url: URL
    ) -> some View {

        Link(destination: url) {

            HStack {
                iconRow(symbol, title)
                Image(systemName: "arrow.up.right")
                    .font(RawdeaTypography.metadata)
                    .foregroundStyle(RawdeaPalette.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .listRowBackground(RawdeaPalette.canvas)
    }

    private func destructiveRow(_ title: String) -> some View {

        Text(title)
            .font(RawdeaTypography.body)
            .foregroundStyle(RawdeaPalette.danger)
            .frame(
                maxWidth: .infinity,
                minHeight: RawdeaSpacing.minimumTouchTarget,
                alignment: .leading
            )
            .contentShape(Rectangle())
    }

    // MARK: - URL validation

    private func configuredHTTPSURL(
        _ value: String
    ) -> URL? {

        guard let url = URL(string: value),
              url.scheme == "https",
              url.host != nil else {

            return nil
        }

        return url
    }

    // MARK: - Log out

    @MainActor
    private func logOut() async {

        guard !authViewModel.isLoading else {
            return
        }

        logoutError = nil

        await authViewModel.signOut()

        if let error = authViewModel.errorMessage {

            logoutError = error
        }
    }
}
