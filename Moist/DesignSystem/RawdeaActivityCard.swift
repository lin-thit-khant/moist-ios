//
//  RawdeaActivityCard.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 24/11/2569 BE.
//


import SwiftUI

/// One flat Activity row. Unread rows carry the accent dot.
struct RawdeaActivityCard: View {

    let group: RawdeaActivityGroup

    var isOpening: Bool = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var notification: RawdeaNotification { group.latest }

    var body: some View {

        HStack(
            alignment: .top,
            spacing: RawdeaSpacing.sm
        ) {

            if !dynamicTypeSize.isAccessibilitySize {
                avatar
            }

            VStack(
                alignment: .leading,
                spacing: RawdeaSpacing.xxs
            ) {

                Text("\(Text(group.subject).fontWeight(notification.isAboutProject ? .bold : .semibold).foregroundStyle(notification.isAboutProject ? RawdeaPalette.link : RawdeaPalette.primaryText)) \(notification.action)")
                    .font(RawdeaTypography.secondary)
                    .foregroundStyle(RawdeaPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                // Large text keeps the row's whole width for the name.
                if dynamicTypeSize.isAccessibilitySize {
                    age
                }

                if let detail = notification.detail {
                    Text(detail)
                        .font(RawdeaTypography.metadata)
                        .foregroundStyle(RawdeaPalette.secondaryText)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !dynamicTypeSize.isAccessibilitySize {
                age
            }

            if isOpening {

                ProgressView()
                    .accessibilityHidden(true)

            } else if !group.isRead {

                Circle()
                    .fill(RawdeaPalette.activityRed)
                    .frame(width: RawdeaSpacing.xs, height: RawdeaSpacing.xs)
                    .padding(.top, RawdeaSpacing.xs)
                    .accessibilityHidden(true)
            }
        }
        .frame(
            minHeight: RawdeaSpacing.minimumTouchTarget,
            alignment: .leading
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(group.isRead ? "Read" : "Unread")
    }

    private var age: some View {
        Text(PostRowView.shortAge(of: notification.createdAt, at: .now))
            .font(RawdeaTypography.metadata)
            .foregroundStyle(RawdeaPalette.secondaryText)
            .accessibilityLabel(PostRowView.relativeAge(of: notification.createdAt, at: .now))
    }

    @ViewBuilder
    private var avatar: some View {

        if notification.isAboutProject {
            RawdeaProjectAvatar(name: notification.subject)
        } else {
            RawdeaInitialAvatar(
                name: notification.actorName,
                colorName: notification.actor?.displayName,
                size: RawdeaSpacing.avatarColumn,
                url: notification.actor?.avatarUrl
            )
        }
    }
}
