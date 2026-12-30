import AppKit

/// Full-screen crosshair overlay on every display; reports the dragged rectangle.
final class Selector {
    private var panels: [NSPanel] = []

    /// `onSelect` gets the screen and a rect in points from that screen's top left, or nil if cancelled.
    init(onSelect: @escaping ((NSScreen, CGRect)?) -> Void) {
        for screen in NSScreen.screens {
            // Non-activating, so the app you're about to record keeps its focus.
            let panel = overlayPanel(frame: screen.frame, level: .screenSaver)
            panel.acceptsMouseMovedEvents = true
            let view = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
            view.onDone = { rect in onSelect(rect.map { (screen, $0) }) }
            panel.contentView = view
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        panels.first { $0.frame.contains(NSEvent.mouseLocation) }?.makeKey()
        NSCursor.crosshair.set()
    }

    func close() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
        NSCursor.arrow.set()
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

func overlayPanel(frame: CGRect, level: NSWindow.Level) -> NSPanel {
    let panel = KeyPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = level
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.setFrame(frame, display: true)
    return panel
}

private final class SelectionView: NSView {
    var onDone: ((CGRect?) -> Void)?
    private var origin: CGPoint?
    private var rect = CGRect.zero

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

    override func mouseDown(with event: NSEvent) { origin = convert(event.locationInWindow, from: nil) }

    override func mouseDragged(with event: NSEvent) {
        guard let o = origin else { return }
        let p = convert(event.locationInWindow, from: nil)
        rect = CGRect(x: min(o.x, p.x), y: min(o.y, p.y), width: abs(p.x - o.x), height: abs(p.y - o.y))
            .intersection(bounds).integral
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        // Treat a click or a tiny accidental drag as a cancel.
        onDone?(rect.width >= 10 && rect.height >= 10 ? rect : nil)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()
        guard rect.width > 0, rect.height > 0 else { return }
        // Nearly clear rather than fully clear: clear pixels let clicks through to the window below.
        NSColor.black.withAlphaComponent(0.01).setFill()
        rect.fill(using: .copy)
        NSColor.white.setStroke()
        NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }
}

/// Red outline drawn just outside the recorded area.
func borderPanel(screen: NSScreen, rect: CGRect) -> NSPanel {
    let width: CGFloat = 2
    let global = CGRect(x: screen.frame.minX + rect.minX, y: screen.frame.maxY - rect.maxY,
                        width: rect.width, height: rect.height)
    let panel = overlayPanel(frame: global.insetBy(dx: -width, dy: -width), level: .statusBar)
    panel.ignoresMouseEvents = true
    let view = NSView()
    view.wantsLayer = true
    view.layer?.borderWidth = width
    view.layer?.borderColor = NSColor.systemRed.cgColor
    panel.contentView = view
    return panel
}
