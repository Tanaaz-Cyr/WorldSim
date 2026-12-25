import AppKit
import MetalKit

/// MTKView subclass that translates mouse / trackpad input into orbit, zoom and picking.
final class PlanetMTKView: MTKView {
    weak var renderer: Renderer?
    var onGlobeClick: ((CGPoint, CGSize, Double, Double) -> Void)?
    /// Called on a plain right-click (not a right-drag orbit) on the globe.
    var onGlobeRightClick: ((CGPoint, CGSize) -> Void)?
    /// Returns true while resource placement or draft-nation placement mode is active.
    var placementCursorProvider: (() -> Bool)?

    private var lastDragPoint: NSPoint = .zero
    private var downPoint: NSPoint = .zero
    private var dragging = false
    private var movedEnough = false
    private var cursorPushed = false
    private var holdingResource = false
    private var suppressClick = false

    override var acceptsFirstResponder: Bool { true }

    /// Cap on the framebuffer pixel count. A full-screen Retina drawable is 8.3 M
    /// pixels; the globe shaders are fragment-heavy, so rendering at native 2x
    /// saturated the GPU. Drawing the globe into ~3 M pixels keeps the frame
    /// light while the SwiftUI panels stay sharp at native resolution.
    private let maxDrawablePixels: CGFloat = 2_400_000

    override func layout() {
        super.layout()
        autoResizeDrawable = false
        resizeDrawableIfNeeded()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeDrawableIfNeeded()
    }

    private func resizeDrawableIfNeeded() {
        autoResizeDrawable = false
        let w = max(bounds.width, 1), h = max(bounds.height, 1)
        let scale = window?.backingScaleFactor ?? 2
        let s = min(scale, sqrt(maxDrawablePixels / (w * h)))
        let target = CGSize(width: max(1, (w * s).rounded()), height: max(1, (h * s).rounded()))
        if drawableSize != target {
            drawableSize = target
        }
    }

    override func resetCursorRects() {
        // The cursor is set dynamically by refreshCursor: a hand (or crosshair
        // while placing a resource) only over the exposed globe background, and
        // the normal arrow over every panel, dialog or box.
    }

    /// Updates the pointer for the current mouse position: hand/crosshair over
    /// the globe background only, normal arrow over any panel, dock or dialog.
    func refreshCursor() {
        guard let window = window, let root = window.contentView else { return }
        let pWindow = window.mouseLocationOutsideOfEventStream
        let pRoot = root.convert(pWindow, from: nil)
        var overBox = false
        if let rv = root as? RootContainerView {
            let overlays: [NSView?] = [rv.modalContainer, rv.loadingContainer, rv.dockContainer, rv.rightContainer, rv.leftContainer]
            for case let v? in overlays where !v.isHidden && v.alphaValue > 0.01 {
                if v.frame.contains(pRoot) { overBox = true; break }
            }
        }
        if !overBox, bounds.contains(convert(pWindow, from: nil)) {
            if placementCursorProvider?() ?? false {
                NSCursor.crosshair.set()
            } else {
                NSCursor.openHand.set()
            }
        } else {
            NSCursor.arrow.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)

        // Resource placement mode: left press-and-hold places the selected resource.
        if let renderer = renderer, renderer.isPlacingResource {
            holdingResource = false
            suppressClick = true
            if let hit = renderer.pick(point: p, viewSize: bounds.size) {
                holdingResource = renderer.beginResourceHold(lat: hit.lat, lon: hit.lon, timestamp: event.timestamp)
                suppressClick = !holdingResource
            }
            return
        }

        downPoint = p
        lastDragPoint = p
        dragging = false
        movedEnough = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let renderer = renderer else { return }
        // Keep the placement point fixed while the deposit charges up.
        if holdingResource { return }
        let p = convert(event.locationInWindow, from: nil)
        if !dragging {
            let dx0 = p.x - downPoint.x
            let dy0 = p.y - downPoint.y
            if dx0 * dx0 + dy0 * dy0 > 4.0 {
                dragging = true
                movedEnough = true
                renderer.cameraDragBegan()
                if !cursorPushed {
                    NSCursor.closedHand.push()
                    cursorPushed = true
                }
                lastDragPoint = p
            }
            return
        }
        let dx = Float(p.x - lastDragPoint.x)
        let dy = Float(p.y - lastDragPoint.y)
        lastDragPoint = p
        renderer.cameraDragged(dx: dx, dy: dy, timestamp: event.timestamp)
    }

    override func mouseUp(with event: NSEvent) {
        guard let renderer = renderer else { return }
        let p = convert(event.locationInWindow, from: nil)
        if holdingResource {
            renderer.endResourceHold(timestamp: event.timestamp)
            holdingResource = false
            suppressClick = false
            return
        }
        if suppressClick {
            suppressClick = false
            return
        }
        if dragging {
            renderer.cameraDragEnded(timestamp: event.timestamp)
            dragging = false
        }
        if cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
        if !movedEnough, let hit = renderer.pick(point: p, viewSize: bounds.size) {
            onGlobeClick?(p, bounds.size, hit.lat, hit.lon)
        }
        movedEnough = false
    }

    override func scrollWheel(with event: NSEvent) {
        guard let renderer = renderer else { return }
        let raw = Float(event.scrollingDeltaY)
        if raw == 0 { return }
        let scale: Float = event.hasPreciseScrollingDeltas ? 0.0045 : 0.04
        let factor = expf(-raw * scale)
        renderer.cameraZoom(factor: clampf(factor, 0.82, 1.22))
    }

    override func magnify(with event: NSEvent) {
        guard let renderer = renderer else { return }
        let m = Float(event.magnification)
        renderer.cameraZoom(factor: 1.0 / max(0.4, 1.0 + m))
    }

    override func rightMouseDown(with event: NSEvent) {
        // Right-drag also orbits; a plain right click is ignored.
        lastDragPoint = convert(event.locationInWindow, from: nil)
        downPoint = lastDragPoint
        dragging = false
        movedEnough = false
    }

    override func rightMouseDragged(with event: NSEvent) {
        guard let renderer = renderer else { return }
        let p = convert(event.locationInWindow, from: nil)
        if !dragging {
            renderer.cameraDragBegan()
            dragging = true
            movedEnough = true
            lastDragPoint = p
            return
        }
        let dx = Float(p.x - lastDragPoint.x)
        let dy = Float(p.y - lastDragPoint.y)
        lastDragPoint = p
        renderer.cameraDragged(dx: dx, dy: dy, timestamp: event.timestamp)
    }

    override func rightMouseUp(with event: NSEvent) {
        if dragging {
            renderer?.cameraDragEnded(timestamp: event.timestamp)
            dragging = false
        }
        if !movedEnough {
            let p = convert(event.locationInWindow, from: nil)
            onGlobeRightClick?(p, bounds.size)
        }
        movedEnough = false
    }
}
