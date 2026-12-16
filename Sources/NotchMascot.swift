import AppKit
import QuartzCore

/// Extend only to the left. The small overlap fills the physical notch's rounded corner.
struct MascotLayout {
    let notch: CGRect
    var band: CGRect {
        let width = min(48, ceil(notch.height * 1.4))
        return CGRect(x: notch.minX - width, y: notch.minY, width: width, height: notch.height)
    }
    var outline: CGRect { band.union(notch) }
    var windowFrame: CGRect {
        CGRect(x: band.minX - 12, y: band.minY - 72, width: band.width + 32, height: band.height + 72)
    }
    static func label(_ count: Int) -> String { count > 99 ? "99+" : String(count) }
}

@MainActor
final class NotchMascot {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private let root = CALayer()
    private let band = CAShapeLayer()
    private let dog = CALayer()
    private let count = CATextLayer()
    private var layout: MascotLayout?
    private var hovering = false
    private var dropping = false
    private var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init() {
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        // Occlude the inward half of the glow throughout hover and drop.
        panel.level = NSWindow.Level(rawValue: NotchFeedback.glowLevel.rawValue + 1)
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        view.layer?.addSublayer(root)
        for layer in [band, dog] { root.addSublayer(layer) }
        band.fillColor = NSColor.black.cgColor
        dog.contents = MascotArtwork.idle
        dog.contentsGravity = .resizeAspect
        dog.minificationFilter = .trilinear
        dog.addSublayer(count)
        dog.actions = ["contents": NSNull(), "opacity": NSNull()]
        count.foregroundColor = NSColor(srgbRed: 1, green: 0.95, blue: 0.84, alpha: 1).cgColor
        count.alignmentMode = .center
    }

    func configure(screen: NSScreen?, notch: CGRect?, tools: Int, concealed: Bool) {
        reset()
        guard let screen, let notch, notch.height > 0 else {
            layout = nil
            panel.orderOut(nil)
            return
        }
        let metrics = MascotLayout(notch: notch)
        layout = metrics
        let frame = metrics.windowFrame
        panel.setFrame(frame, display: false)
        let h = metrics.band.height, w = metrics.band.width
        let bottom = frame.height - h
        let box = CGRect(x: 12, y: bottom, width: w + 20, height: h + 14)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.masksToBounds = true
        root.frame = CGRect(origin: .zero, size: frame.size)
        let radius = min(9, h / 2)
        band.path = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let scale = min((w - 3) / 120, (h - 4) / 54)
        dog.bounds = CGRect(x: 0, y: 0, width: 120 * scale, height: 54 * scale)
        dog.position = CGPoint(x: 12 + w / 2, y: bottom + h / 2)
        let points: CGFloat = tools > 99 ? 17 : (tools > 9 ? 23 : 27)
        let font = NSFont.monospacedDigitSystemFont(ofSize: points * scale, weight: .black)
        count.font = font
        count.fontSize = font.pointSize
        count.contentsScale = screen.backingScaleFactor
        count.string = MascotLayout.label(tools)
        let line = ceil(font.ascender - font.descender)
        count.frame = CGRect(x: 3 * scale, y: 24 * scale - line / 2, width: 46 * scale, height: line)
        CATransaction.commit()
        dog.opacity = concealed ? 0 : 1
        panel.orderFrontRegardless()
    }

    func glowBounds(_ notch: CGRect) -> CGRect {
        guard let layout, layout.notch == notch else { return notch }
        return layout.outline
    }

    func contains(_ point: CGPoint, on screen: NSScreen) -> Bool {
        guard panel.isVisible, !dropping, let layout, screen.frame.contains(layout.notch) else { return false }
        return layout.band.contains(point) || (point.y == layout.band.maxY && point.x >= layout.band.minX && point.x < layout.band.maxX)
    }

    private func reset() {
        hovering = false
        dropping = false
        dog.contents = MascotArtwork.idle
        dog.removeAllAnimations()
        dog.opacity = 1
    }

    private func animateDog(_ key: String, _ values: [CGFloat], _ duration: Double) {
        let motion = CAKeyframeAnimation(keyPath: key)
        motion.values = values
        motion.duration = duration
        motion.calculationMode = .cubic
        if hovering {
            motion.fillMode = .forwards
            motion.isRemovedOnCompletion = false
        }
        dog.add(motion, forKey: key)
    }

    func anticipate(on screen: NSScreen, delay: Double) {
        guard let layout, screen.frame.contains(layout.notch), panel.isVisible, !dropping else { return }
        reset()
        hovering = true
        dog.contents = MascotArtwork.excited
        guard !reduced else { return }
        let t = min(0.24, delay)
        animateDog("transform.rotation.z", [0, 0.035, -0.055, -0.025], t)
        animateDog("transform.scale", [1, 0.93, 1.04, 1.01], t)
    }

    func cancelHover() {
        if hovering { reset() }
    }

    func drop(on screen: NSScreen) {
        guard let layout, screen.frame.contains(layout.notch), panel.isVisible else { return }
        let active = hovering
        reset()
        dropping = true
        dog.contents = MascotArtwork.excited
        // Leave the black extension in place. Only the artwork drops out.
        dog.opacity = 0
        guard !reduced else { return }
        animateDog("transform.translation.y", [0, 1, -9, -31, -61], 0.26)
        animateDog("transform.rotation.z", [active ? -0.025 : 0, 0.12, 0.54, 1.1], 0.26)
        animateDog("transform.scale", [active ? 1.01 : 1, 1.12, 0.88, 0.42], 0.26)
        animateDog("opacity", [1, 1, 1, 0], 0.26)
    }

    func restore() {
        guard layout != nil else { return }
        let returning = dropping || dog.opacity == 0
        reset()
        guard returning else { return }
        if !reduced {
            animateDog("opacity", [0, 1], 0.14)
            animateDog("transform.translation.y", [22, -2, 0], 0.23)
        }
    }
}
