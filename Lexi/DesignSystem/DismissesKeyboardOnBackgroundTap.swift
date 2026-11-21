//
//  DismissesKeyboardOnBackgroundTap.swift
//  Lexi
//

import SwiftUI
import UIKit

/// Adds a window-level tap recognizer that resigns the first responder without
/// intercepting touches meant for rows, buttons, or navigation links.
private struct DismissesKeyboardOnBackgroundTap: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DispatchQueue.main.async {
            context.coordinator.attach(to: view.window)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            context.coordinator.attach(to: uiView.window)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var attachedWindow: UIWindow?

        func attach(to window: UIWindow?) {
            guard let window, window !== attachedWindow else { return }
            attachedWindow = window
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
        }

        @objc private func handleTap() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        /// Without this, a tap that lands directly on another focusable
        /// field (e.g. switching from the emoji field to the name field)
        /// still resigns first responder here first — the keyboard briefly
        /// closes before the tapped field reopens it, which is visible as
        /// the whole sheet dipping down and popping back up. Only fire for
        /// taps that land on something that isn't, or isn't inside, a text
        /// input. The touched view is often an inner subview of the field,
        /// which can't take focus itself, so the whole chain is checked:
        /// otherwise tapping a field's caret or text dismissed the keyboard
        /// and the edit menu (Paste, Select, Copy) never showed.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view {
                if current.canBecomeFirstResponder || current is UITextInput { return false }
                view = current.superview
            }
            return true
        }
    }
}

extension View {
    /// Dismisses the keyboard when the user taps anywhere on screen, including empty
    /// space, without interfering with taps on rows, buttons, or navigation links.
    func dismissesKeyboardOnBackgroundTap() -> some View {
        background(DismissesKeyboardOnBackgroundTap())
    }
}
