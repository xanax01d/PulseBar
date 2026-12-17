import AppKit
import SwiftUI

/// Direct Touch Bar + Mouse touch capture overlay for interactive SwiftUI canvases.
struct TouchBarTouchOverlay: NSViewRepresentable {
    var onTouchDown: ((CGFloat) -> Void)?
    var onTouchMove: ((CGFloat) -> Void)?
    var onCancelTouch: (() -> Void)?

    func makeNSView(context: Context) -> TouchCaptureNSView {
        let view = TouchCaptureNSView()
        view.onTouchDown = onTouchDown
        view.onTouchMove = onTouchMove
        view.onCancelTouch = onCancelTouch
        return view
    }

    func updateNSView(_ nsView: TouchCaptureNSView, context: Context) {
        nsView.onTouchDown = onTouchDown
        nsView.onTouchMove = onTouchMove
        nsView.onCancelTouch = onCancelTouch
    }

    final class TouchCaptureNSView: NSView {
        var onTouchDown: ((CGFloat) -> Void)?
        var onTouchMove: ((CGFloat) -> Void)?
        var onCancelTouch: (() -> Void)?
        private var multiTouchActive = false

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            allowedTouchTypes = [.direct]
            wantsRestingTouches = false
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            allowedTouchTypes = [.direct]
            wantsRestingTouches = false
        }

        override func touchesBegan(with event: NSEvent) {
            let active = event.touches(matching: .touching, in: self)
            if active.count >= 2 {
                multiTouchActive = true
                onCancelTouch?()
                super.touchesBegan(with: event)
                return
            }
            if !multiTouchActive {
                let touches = event.touches(matching: .began, in: self)
                for touch in touches {
                    onTouchDown?(touch.location(in: self).x)
                }
            }
            super.touchesBegan(with: event)
        }

        override func touchesMoved(with event: NSEvent) {
            let active = event.touches(matching: .touching, in: self)
            if active.count >= 2 || multiTouchActive {
                if !multiTouchActive {
                    multiTouchActive = true
                    onCancelTouch?()
                }
                super.touchesMoved(with: event)
                return
            }
            let touches = event.touches(matching: .moved, in: self)
            for touch in touches {
                onTouchMove?(touch.location(in: self).x)
            }
            super.touchesMoved(with: event)
        }

        override func touchesEnded(with event: NSEvent) {
            let remaining = event.touches(matching: .touching, in: self)
            if remaining.isEmpty {
                multiTouchActive = false
            }
            super.touchesEnded(with: event)
        }

        override func touchesCancelled(with event: NSEvent) {
            let remaining = event.touches(matching: .touching, in: self)
            if remaining.isEmpty {
                multiTouchActive = false
            }
            onCancelTouch?()
            super.touchesCancelled(with: event)
        }

        override func mouseDown(with event: NSEvent) {
            let pt = convert(event.locationInWindow, from: nil)
            onTouchDown?(pt.x)
        }

        override func mouseDragged(with event: NSEvent) {
            let pt = convert(event.locationInWindow, from: nil)
            onTouchMove?(pt.x)
        }
    }
}
