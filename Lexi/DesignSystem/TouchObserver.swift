//
//  TouchObserver.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/6/26.
//

import SwiftUI
import UIKit

enum ObservedTouchPhase {
    /// A finger went down at this point, in the observing view's coordinates.
    case began(CGPoint)
    /// The finger lifted.
    case ended
    /// The system took the touch over, for example when a drag lifts. The
    /// finger may still be down.
    case cancelled
}

extension View {
    /// Reports touches that begin inside this view's frame, and how they end.
    ///
    /// It only watches. The recognizer never claims the touch, so system
    /// gestures on the same view, like the drag-to-reorder lift, are
    /// unaffected. (A SwiftUI `DragGesture` in the same place stopped that
    /// drag from starting.)
    func onTouchPhase(_ action: @escaping (ObservedTouchPhase) -> Void) -> some View {
        background(TouchObserver(action: action))
    }
}

private struct TouchObserver: UIViewRepresentable {
    let action: (ObservedTouchPhase) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.action = action
        DispatchQueue.main.async {
            context.coordinator.attach(to: view)
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator {
        var action: (ObservedTouchPhase) -> Void = { _ in }

        private weak var view: UIView?
        private weak var window: UIWindow?
        private var recognizer: PassiveTouchRecognizer?
        /// Whether the touch in progress began inside the view, so its end is
        /// only reported if its start was.
        private var isTracking = false

        func attach(to view: UIView) {
            self.view = view
            guard let window = view.window, window !== self.window else { return }
            detach()
            self.window = window

            let recognizer = PassiveTouchRecognizer()
            recognizer.onBegan = { [weak self] windowPoint in
                guard let self, let view = self.view else { return }
                let point = view.convert(windowPoint, from: nil)
                self.isTracking = view.bounds.contains(point)
                if self.isTracking { self.action(.began(point)) }
            }
            recognizer.onEnded = { [weak self] cancelled in
                guard let self, self.isTracking else { return }
                self.isTracking = false
                self.action(cancelled ? .cancelled : .ended)
            }
            window.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
        }

        func detach() {
            if let recognizer {
                recognizer.view?.removeGestureRecognizer(recognizer)
            }
            recognizer = nil
            window = nil
            isTracking = false
        }
    }
}

/// Reports where a touch begins (window coordinates) and whether it ended or
/// was cancelled, without ever recognising a gesture or cancelling the touch.
private final class PassiveTouchRecognizer: UIGestureRecognizer {
    var onBegan: ((CGPoint) -> Void)?
    var onEnded: ((_ cancelled: Bool) -> Void)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first else { return }
        onBegan?(touch.location(in: nil))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        onEnded?(false)
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        onEnded?(true)
        state = .failed
    }

    /// When the system takes a touch over (a drag lifting, say), this is what
    /// UIKit calls rather than `touchesEnded` or `touchesCancelled`. It also
    /// runs after a normal end, which the coordinator ignores because it has
    /// already stopped tracking by then.
    override func reset() {
        onEnded?(true)
    }
}
