//
//  RawdeaPalette.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 21/11/2569 BE.
//


import SwiftUI
import UIKit

enum RawdeaPalette {

    // MARK: - Main surfaces

    static let canvas = adaptive(
        light: 0xFFFFFF,
        dark: 0x101010
    )

    static let surface = adaptive(
        light: 0xF2F2F2,
        dark: 0x1E1E1E
    )

    // MARK: - Typography

    static let primaryText = adaptive(
        light: 0x000000,
        dark: 0xF3F5F7
    )

    static let secondaryText = adaptive(
        light: 0x6C6C70,
        dark: 0x8E8E93,
        increasedLight: 0x48484A,
        increasedDark: 0xD2D7DC
    )

    /// Quieter than secondaryText, for post ages.
    static let tertiaryText = adaptive(
        light: 0xAEAEB2,
        dark: 0x545456,
        increasedLight: 0x6C6C70,
        increasedDark: 0xAEAEB2
    )

    // MARK: - Avatars

    /// Quiet tints that keep primaryText readable.
    private static let avatarFills = [
        adaptive(light: 0xFBDDCF, dark: 0x4A2E22), // peach
        adaptive(light: 0xF8E9B8, dark: 0x453A17), // butter
        adaptive(light: 0xD9ECCB, dark: 0x28401F), // sage
        adaptive(light: 0xCBEBE3, dark: 0x1B3F38), // mint
        adaptive(light: 0xD0E4F8, dark: 0x1D3550), // sky
        adaptive(light: 0xDEDBF8, dark: 0x2E2D52), // periwinkle
        adaptive(light: 0xEED9F3, dark: 0x43294C), // lilac
        adaptive(light: 0xF8D6E3, dark: 0x4A2634)  // pink
    ]

    static func avatarFill(for name: String) -> Color {
        avatarFills[avatarFillIndex(for: name)]
    }

    /// The same name keeps its colour across launches, which
    /// `hashValue` does not promise.
    static func avatarFillIndex(for name: String) -> Int {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hash = key.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return Int(hash % UInt32(avatarFills.count))
    }

    // MARK: - Accent

    // Selection and primary actions stay monochrome.
    static let accent = adaptive(
        light: 0x000000,
        dark: 0xF3F5F7
    )

    // Use on top of the accent fill.
    static let onAccent = adaptive(
        light: 0xFFFFFF,
        dark: 0x101010
    )

    /// Red for an active Boost and for something unread.
    static let activityRed = adaptive(
        light: 0xFF3040,
        dark: 0xFF3040
    )

    // MARK: - Monochrome fill

    // Primary actions are charcoal in Light Mode and
    // near-white in Dark Mode.

    static let primaryFill = adaptive(
        light: 0x000000,
        dark: 0xF3F5F7
    )

    // Use on top of primaryFill.

    static let onPrimaryFill = adaptive(
        light: 0xFFFFFF,
        dark: 0x101010
    )

    // MARK: - Dividers and borders

    static let divider = adaptive(
        light: 0xE5E5EA,
        dark: 0x2C2C2C
    )

    // Quiet Outline Activity:
    // subtle normally, stronger with Increase Contrast.

    static let activityOutline = adaptive(
        light: 0xE5E5EA,
        dark: 0x2C2C2C,
        increasedLight: 0x858D95,
        increasedDark: 0x7D858E
    )

    // Soft Surface Projects:
    // no visible outline normally;
    // accessible outline with Increase Contrast.

    static let projectOutline = Color(
        uiColor: UIColor { traits in

            guard traits.accessibilityContrast == .high else {
                return UIColor.clear
            }

            let hex: UInt32 =
                traits.userInterfaceStyle == .dark
                ? 0x7D858E
                : 0x858D95

            return makeUIColor(hex)
        }
    )

    // MARK: - Stage track

    // The current stage stays white in both appearances.
    static let stageCurrent = Color.white

    static let stageOutline = adaptive(
        light: 0xCFCFD4,
        dark: 0xCFCFD4,
        increasedLight: 0x48484A,
        increasedDark: 0xCFCFD4
    )

    // MARK: - Links

    /// Every Project name, wherever it is shown.
    static let link = Color(uiColor: .link)

    /// Behind an unread Activity row.
    static let unreadTint = link.opacity(0.08)

    // MARK: - Semantic status

    // Status colors remain distinct from branding.
    // Never communicate errors by color alone.

    static let danger = Color(uiColor: .systemRed)
    static let warning = Color(uiColor: .systemOrange)
    static let success = Color(uiColor: .systemGreen)

    // MARK: - Adaptive color factory

    private static func adaptive(
        light: UInt32,
        dark: UInt32,
        increasedLight: UInt32? = nil,
        increasedDark: UInt32? = nil
    ) -> Color {

        Color(
            uiColor: UIColor { traits in

                let isDark =
                    traits.userInterfaceStyle == .dark

                let increased =
                    traits.accessibilityContrast == .high

                let hex: UInt32

                if isDark {
                    hex = increased
                        ? (increasedDark ?? dark)
                        : dark
                } else {
                    hex = increased
                        ? (increasedLight ?? light)
                        : light
                }

                return makeUIColor(hex)
            }
        )
    }

    private static func makeUIColor(
        _ hex: UInt32
    ) -> UIColor {

        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
