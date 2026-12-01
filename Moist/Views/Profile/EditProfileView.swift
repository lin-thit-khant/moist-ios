//
//  EditProfileView.swift
//  Moist
//
//  Created by Lin Thit Khant on 2/11/2569 BE.
//


import AVFoundation
import PhotosUI
import SwiftUI

struct EditProfileView: View {

    @ObservedObject var viewModel:
        ProfileViewModel

    let profile: Profile

    @Environment(\.dismiss)
    private var dismiss

    @State private var displayName: String
    @State private var username: String
    @State private var bio: String

    @State private var showDiscardConfirmation = false

    @State private var photoChange: ProfilePhotoChange?
    /// The picked photo, decoded once for the preview.
    @State private var pickedImage: UIImage?
    @State private var isLoadingPhoto = false
    @State private var showPhotoOptions = false
    @State private var showPhotoLibrary = false
    @State private var showCamera = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var photoError: String?

    init(
        viewModel: ProfileViewModel,
        profile: Profile
    ) {
        self.viewModel = viewModel
        self.profile = profile

        _displayName = State(
            initialValue: profile.displayname
        )

        _username = State(
            initialValue: profile.username
        )

        _bio = State(
            initialValue: profile.bio
        )
    }

    // MARK: - Validation

    private var trimmedName: String {
        displayName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    private var displayNameCharacterCount: Int {

        RawdeaTextLength.count(displayName)
    }

    private var bioCharacterCount: Int {

        RawdeaTextLength.count(bio)
    }

    private var isValid: Bool {

        displayNameCharacterCount <= 80 &&
        Profile.isValidUsername(username) &&
        bioCharacterCount <= 160
    }

    private var hasUnsavedChanges: Bool {

        photoChange != nil ||
        isLoadingPhoto ||
        displayName != profile.displayname ||
        username != profile.username ||
        bio != profile.bio
    }

    private var hasTextChanges: Bool {

        trimmedName != profile.displayname
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            ) ||
        username != profile.username ||
        bio.trimmingCharacters(
            in: .whitespacesAndNewlines
        ) != profile.bio.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    private var canSave: Bool {

        isValid &&
        (hasTextChanges || photoChange != nil) &&
        !isLoadingPhoto &&
        !viewModel.isSaving
    }

    private var cancelButton: some View {
        Button {
            requestDismissal()
        } label: {
            Image(systemName: "chevron.left")
                .font(.body.weight(.semibold))
                .frame(
                    width: RawdeaSpacing.minimumTouchTarget,
                    height: RawdeaSpacing.minimumTouchTarget,
                    alignment: .leading
                )
                .contentShape(Rectangle())
        }
        .disabled(viewModel.isSaving)
        .accessibilityLabel("Cancel")
    }

    var body: some View {

        Form {

            photoSection

            Section {

                // Wraps instead of truncating at large
                // text sizes. Return adds nothing, and
                // pasted line breaks become spaces.
                TextField(
                    "Your display name",
                    text: $displayName,
                    axis: .vertical
                )
                .lineLimit(1...3)
                .submitLabel(.done)
                .onChange(of: displayName) { _, newValue in
                    if newValue.contains(where: \.isNewline) {
                        let trimmed = newValue.hasSuffix("\n")
                            ? String(newValue.dropLast())
                            : newValue
                        displayName = trimmed
                            .components(separatedBy: .newlines)
                            .joined(separator: " ")
                    }
                }
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .font(RawdeaTypography.body)
                .accessibilityLabel("Display name")
                .disabled(viewModel.isSaving)
                
                characterStatus(
                    count: displayNameCharacterCount,
                    limit: 80
                )

            } header: {

                Text("Display name")

            } footer: {

                Text(
                    "The name on your profile. Up to 80 characters."
                )
            }

            Section {

                TextField(
                    "username",
                    text: $username
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .font(RawdeaTypography.body)
                .accessibilityLabel("Username")
                .disabled(viewModel.isSaving)
                .onChange(of: username) { _, newValue in
                    if newValue != newValue.lowercased() {
                        username = newValue.lowercased()
                    }
                    viewModel.clearMessages()
                }

                if !Profile.isValidUsername(username) {
                    RawdeaInlineError(
                        message: "Use 3 to 24 letters, numbers or underscores."
                    )
                }

            } header: {

                Text("Username")

            } footer: {

                Text("Shown on your posts. Each username belongs to one person.")
            }

            Section {

                // Grows with its content instead of reserving a fixed block.
                TextField(
                    "A little about you",
                    text: $bio,
                    axis: .vertical
                )
                    .font(RawdeaTypography.body)
                    .lineLimit(3...8)
                    .accessibilityLabel("Bio")
                    .disabled(viewModel.isSaving)
                
                characterStatus(
                    count: bioCharacterCount,
                    limit: 160
                )

            } header: {

                Text("Bio")

            } footer: {

                Text(
                    "Share a little about yourself and what you enjoy creating. Up to 160 characters."
                )
            }

            if let error = viewModel.errorMessage {

                Section {

                    RawdeaInlineError(
                        message: error
                    )
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(
            RawdeaPalette.canvas
                .ignoresSafeArea()
        )
        .scrollDismissesKeyboard(.interactively)

        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)

        // Hide the default Back control so
        // Cancel can protect unsaved changes.
        .navigationBarBackButtonHidden(true)

        .toolbar {

            // A flat chevron, like every other way back.
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) {
                    cancelButton
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    cancelButton
                }
            }

            ToolbarItem(
                placement: .confirmationAction
            ) {

                if viewModel.isSaving {

                    ProgressView()
                        .accessibilityLabel("Saving profile")

                } else {

                    Button("Save") {

                        Task {
                            await saveProfile()
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }

        .photosPicker(
            isPresented: $showPhotoLibrary,
            selection: $pickedItem,
            matching: .images
        )
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            usePhoto {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    return nil
                }
                return await RawdeaAvatar.prepared(data)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            RawdeaCameraPicker { image in
                usePhoto {
                    guard let image else { return nil }
                    return await RawdeaAvatar.prepared(image)
                }
            }
                .ignoresSafeArea()
        }

        .confirmationDialog(
            "Discard profile changes?",
            isPresented:
                $showDiscardConfirmation,
            titleVisibility: .visible
        ) {

            Button(
                "Discard Changes",
                role: .destructive
            ) {

                viewModel.clearMessages()
                dismiss()
            }

            Button(
                "Keep Editing",
                role: .cancel
            ) { }

        } message: {

            Text(
                "Your unsaved profile changes will be lost."
            )
        }

        .onAppear {

            viewModel.clearMessages()
        }

        .onChange(of: displayName) { _, _ in

            viewModel.clearMessages()
        }

        .onChange(of: bio) { _, _ in

            viewModel.clearMessages()
        }
    }

    // MARK: - Photo

    private var hasPhoto: Bool {
        switch photoChange {
        case .picked: true
        case .removed: false
        case nil: profile.avatarUrl != nil
        }
    }

    private var photoSection: some View {

        Section {
            VStack(spacing: RawdeaSpacing.xs) {
                Button {
                    showPhotoOptions = true
                } label: {
                    photoPreview
                        .overlay {
                            if isLoadingPhoto {
                                ProgressView()
                                    .frame(width: 92, height: 92)
                                    .background(RawdeaPalette.canvas.opacity(0.7), in: Circle())
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "camera.fill")
                                .font(.footnote)
                                .foregroundStyle(RawdeaPalette.canvas)
                                .frame(width: 30, height: 30)
                                .background(RawdeaPalette.primaryText, in: Circle())
                                .overlay {
                                    Circle().strokeBorder(RawdeaPalette.canvas, lineWidth: 2)
                                }
                        }
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isSaving || isLoadingPhoto)
                .accessibilityLabel(isLoadingPhoto ? "Loading photo" : "Change profile photo")
                .confirmationDialog(
                    "Profile photo",
                    isPresented: $showPhotoOptions
                ) {
                    Button("Choose photo") { showPhotoLibrary = true }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Take photo") {
                            Task { await openCamera() }
                        }
                    }
                    if hasPhoto {
                        Button("Remove photo", role: .destructive) { removePhoto() }
                    }
                    Button("Cancel", role: .cancel) { }
                }

                if let photoError {
                    RawdeaInlineError(message: photoError)
                }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var photoPreview: some View {

        if case .picked = photoChange,
           let pickedImage {

            Image(uiImage: pickedImage)
                .resizable()
                .scaledToFill()
                .frame(width: 92, height: 92)
                .clipShape(Circle())

        } else {

            RawdeaInitialAvatar(
                name: trimmedName.isEmpty ? username : trimmedName,
                size: 92,
                font: .largeTitle.weight(.semibold),
                url: photoChange == .removed ? nil : profile.avatarUrl
            )
        }
    }

    /// Save and Back wait for this, so a slow photo is never lost.
    private func usePhoto(_ load: @escaping () async -> Data?) {

        isLoadingPhoto = true
        photoError = nil
        viewModel.clearMessages()

        Task {
            defer { isLoadingPhoto = false }

            guard let data = await load() else {
                photoError = "That photo couldn't be used. Try another."
                return
            }

            pickedImage = UIImage(data: data)
            photoChange = .picked(data)
        }
    }

    private func openCamera() async {

        // Asks the first time. A refused camera would open black.
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            photoError = "Camera access is off. Turn it on in Settings, under Rawdea."
            return
        }

        photoError = nil
        showCamera = true
    }

    private func removePhoto() {

        photoError = nil
        // With no saved photo, removing a pick is no change at all.
        photoChange = profile.avatarUrl == nil ? nil : .removed
        viewModel.clearMessages()
    }

    // MARK: - Character counts

    private func characterStatus(
        count: Int,
        limit: Int
    ) -> some View {
        RawdeaCharacterLimitText(count: count, limit: limit)
    }

    // MARK: - Cancel

    private func requestDismissal() {

        guard !viewModel.isSaving else {
            return
        }

        if hasUnsavedChanges {

            showDiscardConfirmation = true

        } else {

            viewModel.clearMessages()
            dismiss()
        }
    }

    // MARK: - Save

    @MainActor
    private func saveProfile() async {

        guard canSave else {
            return
        }

        await viewModel.updateProfile(
            displayName: trimmedName,
            username: username,
            bio: bio,
            photo: photoChange,
            textChanged: hasTextChanges
        )

        // ProfileViewModel reports success
        // through its existing status message.
        guard viewModel.errorMessage == nil,
              viewModel.statusMessage != nil else {
            return
        }

        dismiss()
    }
}
