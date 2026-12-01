//
//  RawdeaFlatBackButton.swift
//  Rawdea
//

import SwiftUI
import UIKit

extension View {

    /// A flat chevron in place of the system back button, which
    /// iOS 26 always draws in a glass circle.
    /// Use on a pushed screen. `isHidden` also stops the swipe, for
    /// work that must not be left half done.
    func rawdeaFlatBackButton(isHidden: Bool = false) -> some View {
        modifier(RawdeaFlatBackButton(isHidden: isHidden))
    }
}

private struct RawdeaFlatBackButton: ViewModifier {

    let isHidden: Bool

    @Environment(\.dismiss) private var dismiss
    // False on a stack's first screen, which has nowhere to go.
    @Environment(\.isPresented) private var isPresented

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .toolbar {
                if isPresented && !isHidden {
                    if #available(iOS 26.0, *) {
                        ToolbarItem(placement: .topBarLeading) {
                            button
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarLeading) {
                            button
                        }
                    }
                }
            }
            // Hiding the system button also turns swipe-back off.
            .background(SwipeBackRestorer(isBlocked: isHidden))
    }

    private var button: some View {
        Button {
            dismiss()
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
        .accessibilityLabel("Back")
    }
}

/// Lets the edge swipe go back while this screen is showing, and
/// puts the system's own setting back afterwards.
private struct SwipeBackRestorer: UIViewControllerRepresentable {

    let isBlocked: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isBlocked = isBlocked
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {

        var isBlocked = false
        private weak var systemDelegate: UIGestureRecognizerDelegate?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let swipe = navigationController?.interactivePopGestureRecognizer,
                  swipe.delegate !== self else { return }
            systemDelegate = swipe.delegate
            swipe.delegate = self
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let swipe = navigationController?.interactivePopGestureRecognizer,
                  swipe.delegate === self else { return }
            swipe.delegate = systemDelegate
        }

        // Nothing to go back to on a stack's first screen.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            !isBlocked && (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
