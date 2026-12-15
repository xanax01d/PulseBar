import AppKit
import SwiftUI

/// Direct Touch Bar + Mouse touch capture overlay for interactive SwiftUI canvases.
struct TouchBarTouchOverlay: NSViewRepresentable {
    var onTouchDown: ((CGFloat) -> Void)?
    var onTouchMove: ((CGFloat) -> Void)?

    func makeNSView(context: Context) -> TouchCaptureNSView {
        let view = TouchCaptureNSView()
        view.onTouchDown = onTouchDown
        view.onTouchMove = onTouchMove
        return view
    }

    func updateNSView(_ nsView: TouchCaptureNSView, context: Context) {
        nsView.onTouchDown = onTouchDown
        nsView.onTouchMove = onTouchMove
    }

    final class TouchCaptureNSView: NSView {
        var onTouchDown: ((CGFloat) -> Void)?
        var onTouchMove: ((CGFloat) -> Void)?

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
            let touches = event.touches(matching: .began, in: self)
            for touch in touches {
                onTouchDown?(touch.location(in: self).x)
            }
            super.touchesBegan(with: event)
        }

        override func touchesMoved(with event: NSEvent) {
            let touches = event.touches(matching: .moved, in: self)
            for touch in touches {
                onTouchMove?(touch.location(in: self).x)
            }
            super.touchesMoved(with: event)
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
