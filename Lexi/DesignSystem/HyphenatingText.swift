//
//  HyphenatingText.swift
//  Lexi
//

import SwiftUI
import UIKit

/// A centered, multi-line label that hyphenates long words at line wraps, so a wrap
/// mid-word is visually distinguishable from a wrap between two separate words.
/// SwiftUI's `Text` has no confirmed hyphen-insertion modifier, so this wraps `UILabel`
/// to get locale-aware automatic hyphenation via `NSParagraphStyle.hyphenationFactor`.
struct HyphenatingText: UIViewRepresentable {
    let text: String
    let fontSize: Double
    let weight: UIFont.Weight
    let color: Color

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.hyphenationFactor = 1.0
        paragraphStyle.alignment = .center
        paragraphStyle.lineBreakMode = .byWordWrapping

        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.systemFont(ofSize: CGFloat(fontSize), weight: weight),
                .foregroundColor: UIColor(color),
                .paragraphStyle: paragraphStyle
            ]
        )
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height.rounded(.up))
    }
}
