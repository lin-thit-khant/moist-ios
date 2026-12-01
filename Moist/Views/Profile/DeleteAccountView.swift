//
//  DeleteAccountView.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 20/11/2569 BE.
//


import SwiftUI

/// Step 1 lists what goes, step 2 asks for DELETE. Step 3 is
/// `AccountDeletedView`, shown after the app has signed out.
struct DeleteAccountView: View {

    @EnvironmentObject private var authViewModel:
        AuthViewModel

    @Environment(\.dismiss) private var dismiss

    private enum Step {
        case review
        case verify
    }

    @State private var step = Step.review
    @State private var confirmation = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    static func isConfirmed(_ text: String) -> Bool {
        text == "DELETE"
    }

    private var canDelete: Bool {
        Self.isConfirmed(confirmation) && !isDeleting
    }

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: RawdeaSpacing.md) {

                switch step {
                case .review: reviewStep
                case .verify: verifyStep
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(RawdeaSpacing.screenInset)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(
            RawdeaPalette.canvas
                .ignoresSafeArea()
        )
        .rawdeaFlatBackButton(isHidden: isDeleting)
        .navigationTitle("Delete account")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(isDeleting)
    }

    // MARK: - Step 1

    @ViewBuilder
    private var reviewStep: some View {

        heading("Delete your account?")

        VStack(alignment: .leading, spacing: RawdeaSpacing.xs) {
            point("Your profile, photo, posts and comments are removed.")
            point("Your Projects, follows, saved posts and notifications are removed.")
            point("Other people's posts in your Projects move back to their own space. Any that no longer pass the content filter are removed.")
            point("Reports you sent or received may be kept for safety, including the reported text and username.")
            point("If your account is suspended, your email address can't be used to sign up again.")
            point("This can't be undone.")
        }

        RawdeaPrimaryButton("Continue") {
            step = .verify
        }

        cancelButton
    }

    // MARK: - Step 2

    @ViewBuilder
    private var verifyStep: some View {

        heading("Type DELETE to confirm")

        TextField("DELETE", text: $confirmation)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .font(RawdeaTypography.body)
            .padding(.horizontal, RawdeaSpacing.sm)
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(RawdeaPalette.divider)
            )
            .disabled(isDeleting)
            .accessibilityLabel("Type DELETE to confirm")

        if let errorMessage {
            RawdeaInlineError(message: errorMessage)
        }

        Button(role: .destructive) {
            Task { await deleteAccount() }
        } label: {
            Group {
                if isDeleting {
                    ProgressView()
                        .tint(.white)
                        .accessibilityLabel("Deleting account")
                } else {
                    Text("Delete my account")
                        .font(RawdeaTypography.authorName)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: RawdeaSpacing.minimumTouchTarget)
            .background(
                RawdeaPalette.danger.opacity(canDelete || isDeleting ? 1 : 0.4),
                in: RoundedRectangle(cornerRadius: 10)
            )
        }
        .buttonStyle(.plain)
        .disabled(!canDelete)

        cancelButton
    }

    // MARK: - Pieces

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(RawdeaTypography.screenTitle)
            .foregroundStyle(RawdeaPalette.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func point(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: RawdeaSpacing.xs) {
            Text("•")
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(RawdeaTypography.body)
        .foregroundStyle(RawdeaPalette.primaryText)
    }

    private var cancelButton: some View {
        Button("Cancel") {
            dismiss()
        }
        .font(RawdeaTypography.body)
        .foregroundStyle(RawdeaPalette.primaryText)
        .frame(maxWidth: .infinity, minHeight: RawdeaSpacing.minimumTouchTarget)
        .disabled(isDeleting)
    }

    @MainActor
    private func deleteAccount() async {

        guard canDelete else { return }

        // Read now: the session may end before the reply arrives.
        let userId = authViewModel.sessionUserId

        isDeleting = true
        errorMessage = nil

        do {

            try await SafetyService()
                .deleteMyAccount()

        } catch {

            errorMessage = error.localizedDescription
            isDeleting = false
            return
        }

        await authViewModel.finishAccountDeletion(userId: userId)
    }
}

// MARK: - Step 3

struct AccountDeletedView: View {

    let onDone: () -> Void

    var body: some View {

        VStack(alignment: .leading, spacing: RawdeaSpacing.md) {

            Text("Account deleted")
                .font(RawdeaTypography.screenTitle)
                .foregroundStyle(RawdeaPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text("You're signed out. Reports you sent or received may be kept for safety.")
                .font(RawdeaTypography.body)
                .foregroundStyle(RawdeaPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            RawdeaPrimaryButton("Back to welcome", action: onDone)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(RawdeaSpacing.screenInset)
    }
}
