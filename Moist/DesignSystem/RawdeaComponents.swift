//
//  RawdeaComponents.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 21/11/2569 BE.
//


import SwiftUI

struct RawdeaInitialAvatar: View {
    let name: String
    /// The display name, where `name` is a username. It picks the colour.
    var colorName: String? = nil
    var size: CGFloat = RawdeaSpacing.avatarColumn
    var font: Font = RawdeaTypography.sectionTitle
    /// A profile photo's stored address. The initial shows until it
    /// loads, and stays if there is none.
    var url: String? = nil

    @State private var loaded: (url: URL, image: UIImage)?

    private var photoURL: URL? {
        RawdeaAvatar.server.flatMap { RawdeaAvatar.url(from: url, server: $0) }
    }

    private var photo: UIImage? {
        guard let photoURL else { return nil }
        return RawdeaAvatarCache.shared.cached(photoURL)
            ?? (loaded?.url == photoURL ? loaded?.image : nil)
    }

    var body: some View {
        Text(String(name.first(where: \.isLetter) ?? "?").uppercased())
            .font(font)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(RawdeaPalette.primaryText)
            .frame(width: size, height: size)
            .background(
                RawdeaPalette.avatarFill(for: colorName.flatMap { $0.isEmpty ? nil : $0 } ?? name),
                in: Circle()
            )
            .overlay {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                }
            }
            .task(id: photoURL) {
                guard let photoURL,
                      let image = await RawdeaAvatarCache.shared.image(for: photoURL) else { return }
                loaded = (photoURL, image)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Project Avatar

/// A Project's initial in the same kind of circle as a person.
struct RawdeaProjectAvatar: View {
    let name: String
    var size: CGFloat = RawdeaSpacing.avatarColumn

    var body: some View {
        RawdeaInitialAvatar(name: name, size: size)
    }
}

// MARK: - Character Limit

/// Quiet until text nears its limit, then shows what is left,
/// and becomes an error once the limit is passed.
struct RawdeaCharacterLimitText: View {
    let count: Int
    let limit: Int
    /// How close to the limit the remaining count starts showing.
    var threshold: Int = 20

    var body: some View {
        let remaining = limit - count

        if remaining < 0 {
            Label(
                "\(-remaining) over the \(limit)-character limit",
                systemImage: "exclamationmark.circle"
            )
            .font(RawdeaTypography.caption)
            .foregroundStyle(RawdeaPalette.danger)
        } else if remaining <= threshold {
            Text(remaining == 1 ? "1 character left" : "\(remaining) characters left")
                .font(RawdeaTypography.caption)
                .foregroundStyle(RawdeaPalette.secondaryText)
        }
    }
}

// MARK: - Follow Button

/// Shared compact Follow / Following pill for people and Projects.
struct RawdeaFollowButton: View {
    let isFollowing: Bool
    let isUpdating: Bool
    var isBlocked: Bool = false
    /// Fills the row, as the main action of a profile.
    var isWide: Bool = false
    /// Smaller text for a button inside a list row.
    var isCompact: Bool = false
    let followLabel: String
    let unfollowLabel: String
    let action: () -> Void

    var body: some View {
        let isMuted = isFollowing || isBlocked
        let foreground = isMuted ? RawdeaPalette.primaryText : RawdeaPalette.onPrimaryFill
        let background = isMuted ? RawdeaPalette.canvas : RawdeaPalette.primaryFill
        let shape = RoundedRectangle(cornerRadius: RawdeaSpacing.buttonRadius)

        Button(action: action) {
            HStack(spacing: RawdeaSpacing.xs) {
                if isUpdating {
                    ProgressView()
                        .tint(foreground)
                        .accessibilityHidden(true)
                }

                Text(isFollowing ? "Following" : "Follow")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(isCompact
                ? RawdeaTypography.metadata.weight(.semibold)
                : RawdeaTypography.authorName)
            .foregroundStyle(foreground)
            .padding(.horizontal, isCompact ? RawdeaSpacing.xs : RawdeaSpacing.sm)
            .padding(.vertical, RawdeaSpacing.xs)
            .frame(maxWidth: isWide ? .infinity : nil)
            .background(background, in: shape)
            .overlay {
                if isMuted {
                    shape.strokeBorder(RawdeaPalette.activityOutline)
                        .allowsHitTesting(false)
                }
            }
            // The pill looks small but keeps a full target.
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isUpdating || isBlocked)
        // One explicit element: SwiftUI otherwise drops the button role after
        // the label changes from icon + text back to text only.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isFollowing ? unfollowLabel : followLabel)
        .accessibilityValue(isUpdating ? "Updating" : isFollowing ? "Following" : "Not following")
    }
}

// MARK: - Outline Pill

/// A quiet secondary action, such as Edit Profile.
struct RawdeaOutlinePillLabel: View {

    let title: String

    var body: some View {
        Text(title)
            .font(RawdeaTypography.authorName)
            .foregroundStyle(RawdeaPalette.primaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, RawdeaSpacing.xs)
            .padding(.vertical, RawdeaSpacing.xs)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: RawdeaSpacing.buttonRadius)
                    .strokeBorder(RawdeaPalette.activityOutline)
            }
            .frame(minHeight: RawdeaSpacing.minimumTouchTarget)
            .contentShape(Rectangle())
    }
}

// MARK: - Primary Button

struct RawdeaPrimaryButton: View {

    let title: String
    let isLoading: Bool
    let isEnabled: Bool
    let action: () -> Void

    init(
        _ title: String,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {

        self.title = title
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    private var usesAccent: Bool {

        isEnabled || isLoading
    }

    private var foregroundColor: Color {

        usesAccent
        ? RawdeaPalette.onPrimaryFill
        : RawdeaPalette.secondaryText
    }

    private var backgroundColor: Color {

        usesAccent
        ? RawdeaPalette.primaryFill
        : RawdeaPalette.surface
    }

    var body: some View {

        Button(action: action) {

            HStack(
                spacing: RawdeaSpacing.sm
            ) {

                if isLoading {

                    ProgressView()
                        .tint(foregroundColor)
                        .accessibilityHidden(true)
                }

                Text(
                    isLoading
                    ? "\(title)…"
                    : title
                )
                .font(RawdeaTypography.button)
                .multilineTextAlignment(.center)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
            }
            .frame(maxWidth: .infinity)
            .frame(
                minHeight: RawdeaSpacing.minimumTouchTarget
            )
            .padding(
                .horizontal,
                RawdeaSpacing.md
            )
            .padding(
                .vertical,
                RawdeaSpacing.xs
            )
            .foregroundStyle(foregroundColor)
            .background(
                backgroundColor,
                in: RoundedRectangle(
                    cornerRadius: RawdeaSpacing.buttonRadius,
                    style: .continuous
                )
            )
            .overlay {

                if !usesAccent {

                    RoundedRectangle(
                        cornerRadius: RawdeaSpacing.buttonRadius,
                        style: .continuous
                    )
                    .strokeBorder(
                        RawdeaPalette.activityOutline,
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .accessibilityLabel(
            isLoading
            ? "\(title), in progress"
            : title
        )
    }
}

// MARK: - Soft Surface Project Container

struct RawdeaProjectSurface<Content: View>: View {

    let content: Content

    init(
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
    }

    var body: some View {

        content
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .padding(RawdeaSpacing.cardPadding)
            .background(
                RawdeaPalette.surface,
                in: RoundedRectangle(
                    cornerRadius: RawdeaSpacing.cardRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: RawdeaSpacing.cardRadius,
                    style: .continuous
                )
                .strokeBorder(
                    RawdeaPalette.projectOutline,
                    lineWidth: 1
                )
            }
    }
}

// MARK: - Quiet Outline Activity Container

struct RawdeaActivitySurface<Content: View>: View {

    let content: Content

    init(
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
    }

    var body: some View {

        content
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .padding(RawdeaSpacing.cardPadding)
            .background(
                RawdeaPalette.canvas,
                in: RoundedRectangle(
                    cornerRadius: RawdeaSpacing.cardRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: RawdeaSpacing.cardRadius,
                    style: .continuous
                )
                .strokeBorder(
                    RawdeaPalette.activityOutline,
                    lineWidth: 1
                )
            }
    }
}

// MARK: - Bare Minimal Empty State

struct RawdeaEmptyState: View {

    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize

    let symbol: String
    let title: String
    let message: String

    let actionTitle: String?
    let action: (() -> Void)?

    init(
        symbol: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {

        VStack(spacing: RawdeaSpacing.sm) {

            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: symbol)
                    .font(.system(.title, weight: .regular))
                    .foregroundStyle(
                        RawdeaPalette.secondaryText
                    )
                    .accessibilityHidden(true)
            }

            Text(title)
                .font(RawdeaTypography.sectionTitle)
                .foregroundStyle(
                    RawdeaPalette.primaryText
                )
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(RawdeaTypography.secondary)
                .foregroundStyle(
                    RawdeaPalette.secondaryText
                )
                .multilineTextAlignment(.center)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )

            if let actionTitle,
               let action {

                Button(action: action) {
                    Text(actionTitle)
                        .font(RawdeaTypography.button)
                        .frame(
                            minWidth: RawdeaSpacing.minimumTouchTarget,
                            minHeight: RawdeaSpacing.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(RawdeaPalette.primaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, RawdeaSpacing.lg)
        .padding(.vertical, RawdeaSpacing.xl)
    }
}

// MARK: - Accessible Inline Error

struct RawdeaInlineError: View {

    let message: String

    var body: some View {

        HStack(
            alignment: .firstTextBaseline,
            spacing: RawdeaSpacing.xs
        ) {

            Image(
                systemName: "exclamationmark.circle.fill"
            )
            .foregroundStyle(RawdeaPalette.danger)

            Text(message)
                .font(RawdeaTypography.secondary)
                .foregroundStyle(
                    RawdeaPalette.primaryText
                )
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Error. \(message)")
    }
}

