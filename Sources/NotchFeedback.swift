import AppKit
import QuartzCore

@MainActor
final class NotchFeedback {
    static let glowLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
    private static let glowMargin: CGFloat = 12
    private let window: NSPanel
    private let color = CAGradientLayer()
    private let highlight = CALayer()
    private var generation = 0

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.level = Self.glowLevel
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let view = NSView()
        view.wantsLayer = true
        window.contentView = view
        view.layer?.addSublayer(color)
        view.layer?.addSublayer(highlight)

        color.startPoint = CGPoint(x: 0, y: 0.5)
        color.endPoint = CGPoint(x: 1, y: 0.5)
        color.colors = [
            NSColor(srgbRed: 0.62, green: 0.32, blue: 1, alpha: 1).cgColor,
            NSColor(srgbRed: 0.31, green: 0.63, blue: 1, alpha: 1).cgColor,
            NSColor(srgbRed: 0.10, green: 1, blue: 0.88, alpha: 1).cgColor
        ]
        highlight.backgroundColor = NSColor(srgbRed: 0.71, green: 1, blue: 0.98, alpha: 1).cgColor
    }

    func begin(at region: CGRect, edgeY: CGFloat, delay: TimeInterval) {
        generation += 1
        let hasNotch = edgeY == region.minY
        let margin = Self.glowMargin
        let height = (hasNotch ? region.height : 0) + 2 * margin
        let frame = NSRect(x: region.minX - margin, y: edgeY - margin,
                           width: region.width + 2 * margin, height: height)
        window.setFrame(frame, display: false)
        let canvas = CGRect(origin: .zero, size: frame.size)
        let path = edgePath(in: canvas, hasNotch: hasNotch)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = hasNotch ? max(0.15, min(delay / 0.82, 0.60)) : max(0.30, min(delay, 0.42)) / 0.70

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        color.frame = canvas
        color.mask = glowMask(in: canvas, along: path)
        highlight.frame = canvas
        highlight.isHidden = reduceMotion
        highlight.mask = reduceMotion ? nil : glowMask(in: canvas, along: path, movingFor: duration)
        CATransaction.commit()
        window.alphaValue = 1
        window.orderFrontRegardless()
    }

    private func edgePath(in canvas: CGRect, hasNotch: Bool) -> CGPath {
        let margin = Self.glowMargin
        let right = canvas.width - margin
        let top = canvas.height - margin
        let path = CGMutablePath()
        if hasNotch {
            let radius = min(9, (right - margin) / 4, (top - margin) / 2)
            path.move(to: CGPoint(x: margin, y: top + margin))
            path.addArc(tangent1End: CGPoint(x: margin, y: margin),
                        tangent2End: CGPoint(x: right, y: margin), radius: radius)
            path.addArc(tangent1End: CGPoint(x: right, y: margin),
                        tangent2End: CGPoint(x: right, y: top), radius: radius)
            path.addLine(to: CGPoint(x: right, y: top + margin))
        } else {
            path.move(to: CGPoint(x: margin, y: margin))
            path.addLine(to: CGPoint(x: right, y: margin))
        }
        return path
    }

    private func glowMask(in canvas: CGRect, along path: CGPath, movingFor duration: TimeInterval? = nil) -> CALayer {
        let mask = CALayer()
        mask.frame = canvas
        // Layer progressively narrower, brighter strokes to feather the light without a solid border.
        let bands: [(width: CGFloat, alpha: CGFloat)] = [
            (22, 0.025), (20, 0.030), (18, 0.040), (16, 0.053), (14, 0.070),
            (12, 0.090), (10, 0.121), (8, 0.146), (6, 0.18), (4, 0.24), (2, 0.23)
        ]
        for band in bands {
            let stroke = CAShapeLayer()
            stroke.frame = canvas
            stroke.path = path
            stroke.fillColor = nil
            stroke.strokeColor = NSColor.white.withAlphaComponent(band.alpha).cgColor
            stroke.lineWidth = band.width
            stroke.lineCap = .round
            if let duration {
                stroke.strokeEnd = 0
                addChase(to: stroke, duration: duration)
            }
            mask.addSublayer(stroke)
        }
        return mask
    }

    private func addChase(to stroke: CAShapeLayer, duration: TimeInterval) {
        let leading = CAKeyframeAnimation(keyPath: "strokeEnd")
        leading.values = [0, 1, 1]
        leading.keyTimes = [0, 0.82, 1]
        let trailing = CAKeyframeAnimation(keyPath: "strokeStart")
        trailing.values = [0, 0, 1]
        trailing.keyTimes = [0, 0.18, 1]
        let chase = CAAnimationGroup()
        leading.duration = duration
        trailing.duration = duration
        chase.animations = [leading, trailing]
        chase.duration = duration
        chase.repeatCount = .infinity
        stroke.add(chase, forKey: "chase")
    }

    func end() {
        generation += 1
        guard window.isVisible else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            window.orderOut(nil)
            return
        }
        let closingGeneration = generation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            window.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == closingGeneration else { return }
                self.window.orderOut(nil)
            }
        }
    }

    func cancel() {
        generation += 1
        window.orderOut(nil)
    }
}
