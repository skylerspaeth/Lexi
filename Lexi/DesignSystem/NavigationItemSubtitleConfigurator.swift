import SwiftUI
import UIKit

/// Shows `subtitle` under a screen's navigation title, in both the large
/// title and the compact bar it collapses into. Apply as a `.background` of
/// the view that sets `.navigationTitle`.
///
/// Sets `UINavigationItem.largeAttributedSubtitle`/`attributedSubtitle`
/// directly rather than SwiftUI's `.navigationSubtitle` or a `ToolbarItem`
/// at `.subtitle`/`.largeSubtitle`, because those either render at a fixed
/// size we can't restyle (not even through `UINavigationBarAppearance`'s
/// `subtitleTextAttributes`/`largeSubtitleTextAttributes`) or center the
/// subtitle regardless of the content view's own alignment — this app
/// wants it left-aligned under the title, at a specific font/color.
///
/// The subtitle must be on the navigation item before the bar first lays
/// out for the screen. The bar only measures the large title's height at
/// that point, so a subtitle that arrives later is drawn in a bar that has
/// no room for it, and the large title is pushed up under the toolbar
/// buttons. `didMoveToWindow` runs before that layout pass, so it's set
/// there synchronously as well as on every SwiftUI update.
///
/// Don't force the bar to rebuild (for example by toggling
/// `prefersLargeTitles`) to pick up a change. The bar's height changes
/// underneath the scroll view, which then settles with the large title
/// collapsed.
struct NavigationItemSubtitleConfigurator: UIViewRepresentable {
    var subtitle: String

    func makeUIView(context: Context) -> UIView {
        let hostView = SubtitleHostView()
        hostView.onMoveToWindow = { [weak hostView] in
            guard let hostView else { return }
            Self.apply(to: hostView)
        }
        return hostView
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let hostView = uiView as? SubtitleHostView else { return }
        hostView.subtitle = subtitle
        Self.apply(to: hostView)
    }

    private static func apply(to hostView: SubtitleHostView) {
        guard let viewController = hostView.parentViewController,
              let subtitle = hostView.subtitle else { return }
        let item = viewController.navigationItem

        var large = AttributedString(subtitle)
        large.font = UIFont.preferredFont(forTextStyle: .body)
        large.foregroundColor = UIColor.secondaryLabel
        item.largeAttributedSubtitle = large

        // Without this, the compact bar has no subtitle counterpart to
        // interpolate/crossfade into as the large title collapses on
        // scroll (e.g. an interactive drag that doesn't fully commit),
        // so only the title animates and the subtitle just pops away.
        var compact = AttributedString(subtitle)
        compact.font = UIFont.preferredFont(forTextStyle: .footnote)
        compact.foregroundColor = UIColor.secondaryLabel
        item.attributedSubtitle = compact
    }

    final class SubtitleHostView: UIView {
        var subtitle: String?
        var onMoveToWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onMoveToWindow?()
            }
        }
    }
}

private extension UIResponder {
    var parentViewController: UIViewController? {
        next as? UIViewController ?? next?.parentViewController
    }
}
