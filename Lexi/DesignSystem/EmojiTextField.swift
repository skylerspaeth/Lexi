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
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        @Binding private var text: String

        init(text: Binding<String>) {
            _text = text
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
