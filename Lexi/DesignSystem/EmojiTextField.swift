//
//  EmojiTextField.swift
//  Lexi
//

import SwiftUI
import UIKit

/// A single-character text field that defaults to the emoji keyboard and rejects
/// any input that isn't itself an emoji, even if the user switches keyboards.
struct EmojiTextField: UIViewRepresentable {
    @Binding var text: String
    var font: UIFont = .systemFont(ofSize: 26)
    /// Mirrors first-responder state out to SwiftUI so a caller can draw its
    /// own focus ring — `UITextField`'s own caret is hidden (see
    /// `UnderlyingEmojiTextField.caretRect`), so without this there'd be no
    /// visual sign the field is active at all.
    var isFocused: Binding<Bool>?

    func makeUIView(context: Context) -> UnderlyingEmojiTextField {
        let textField = UnderlyingEmojiTextField()
        textField.delegate = context.coordinator
        textField.font = font
        textField.textAlignment = .center
        textField.text = text
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.setContentHuggingPriority(.required, for: .horizontal)
        return textField
    }

    func updateUIView(_ uiView: UnderlyingEmojiTextField, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, isFocused: isFocused)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        @Binding private var text: String
        private var isFocused: Binding<Bool>?

        init(text: Binding<String>, isFocused: Binding<Bool>?) {
            _text = text
            self.isFocused = isFocused
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            isFocused?.wrappedValue = true
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            if string.isEmpty {
                text = ""
                textField.text = ""
                return false
            }

            guard string.allSatisfy(\.isEmoji), let lastEmoji = string.last else {
                return false
            }

            let newValue = String(lastEmoji)
            text = newValue
            textField.text = newValue
            textField.resignFirstResponder()
            return false
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            text = textField.text ?? text
            isFocused?.wrappedValue = false
        }
    }
}

final class UnderlyingEmojiTextField: UITextField {
    override var textInputMode: UITextInputMode? {
        for mode in UITextInputMode.activeInputModes where mode.primaryLanguage == "emoji" {
            return mode
        }
        return super.textInputMode
    }

    /// The only touch interaction this field actually needs — tapping it
    /// focuses it and brings up the keyboard. Kept as an explicit allowlist
    /// entry for `addGestureRecognizer` below.
    private lazy var focusTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleFocusTap))

    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(focusTapGesture)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleFocusTap() {
        // Calling becomeFirstResponder() while already first responder
        // still makes UIKit briefly resign/reacquire it — visible as the
        // keyboard flickering closed and immediately back open. Tapping an
        // already-active field instead toggles it off, like tapping a
        // pressed toggle button.
        if isFirstResponder {
            resignFirstResponder()
        } else {
            becomeFirstResponder()
        }
    }

    /// Only one emoji is ever shown, so a blinking caret next to it just
    /// reads as visual noise — hide it while still bringing up the keyboard
    /// normally on tap.
    override func caretRect(for position: UITextPosition) -> CGRect {
        .zero
    }

    /// Suppresses caret dragging, text selection, and the magnifying loupe
    /// entirely — there's nothing to select or reposition in a single-emoji
    /// field. Blocklisting just `UILongPressGestureRecognizer` isn't
    /// reliable here: `UITextField` wires up its editing-session gestures
    /// (which is when the loupe actually appears) separately from the ones
    /// present before the field becomes first responder. Allowlisting only
    /// our own tap-to-focus gesture — and dropping every other recognizer
    /// `UITextField` tries to attach, whenever it tries to attach it — is
    /// the reliable way to block it.
    override func addGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        guard gestureRecognizer === focusTapGesture else { return }
        super.addGestureRecognizer(gestureRecognizer)
    }

    /// The loupe (and caret-drag/selection behavior generally) is actually
    /// implemented via `UITextInteraction`, a `UIInteraction` — a separate
    /// mechanism from gesture recognizers, which is why blocking those
    /// alone didn't fully suppress it. Nothing here needs any `UIInteraction`
    /// at all: tap-to-focus is handled by our own `focusTapGesture` above,
    /// independent of this.
    override func addInteraction(_ interaction: UIInteraction) {}
}

private extension Character {
    var isSimpleEmoji: Bool {
        guard let firstScalar = unicodeScalars.first else { return false }
        return firstScalar.properties.isEmoji && (firstScalar.value > 0x238C || unicodeScalars.count > 1)
    }

    var isCombinedIntoEmoji: Bool {
        unicodeScalars.count > 1 && unicodeScalars.contains { $0.properties.isJoinControl || $0.properties.isVariationSelector }
    }

    var isEmoji: Bool { isSimpleEmoji || isCombinedIntoEmoji }
}
