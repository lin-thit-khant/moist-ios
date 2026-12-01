//
//  RawdeaAppearanceTests.swift
//  Rawdea
//
//  Created by Lin Thit Khant on 25/11/2569 BE.
//

import SwiftUI
import XCTest
@testable import Rawdea

final class RawdeaAppearanceTests: XCTestCase {

    @MainActor
    func testUnreadBellIsTabIconSized() {

        let image = RawdeaMainTabView.unreadBell(filled: false, style: .light)

        XCTAssertLessThan(image.size.height, 32)
        XCTAssertLessThan(image.size.width, 44)
    }

    func testAvatarColorFollowsTheName() {

        let index = RawdeaPalette.avatarFillIndex(for: "Design Reviewer")

        XCTAssertEqual(RawdeaPalette.avatarFillIndex(for: " design reviewer "), index)
        XCTAssertGreaterThan(
            Set(["Ana", "Ben", "Cho", "Dee", "Eli", "Fay"]
                .map(RawdeaPalette.avatarFillIndex(for:))).count,
            1
        )
    }

    func testSystemAppearanceUsesDevicePreference() {

        XCTAssertNil(
            RawdeaAppearance.system
                .preferredColorScheme
        )
    }

    func testLightAppearance() {

        XCTAssertEqual(
            RawdeaAppearance.light
                .preferredColorScheme,
            ColorScheme.light
        )
    }

    func testDarkAppearance() {

        XCTAssertEqual(
            RawdeaAppearance.dark
                .preferredColorScheme,
            ColorScheme.dark
        )
    }

    func testStoredValuesCanBeRestored() {

        for appearance in
            RawdeaAppearance.allCases {

            XCTAssertEqual(
                RawdeaAppearance(
                    rawValue: appearance.rawValue
                ),
                appearance
            )
        }
    }

    func testInvalidStoredValueUsesSystemFallback() {

        let appearance =
            RawdeaAppearance(
                rawValue: "unknown"
            ) ?? .system

        XCTAssertEqual(
            appearance,
            .system
        )
    }
}

