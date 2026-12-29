import WebKit
import AppKit
import QuartzCore
import CoreImage

extension CardAccent {
    var swatch: (name: String, color: NSColor) {
        let name: String
        let rgb: Int
        switch self {
        case .peach: (name, rgb) = (L("蜜桃橙"), 0xFFAB87)
        case .mint: (name, rgb) = (L("薄荷绿"), 0x72DAB3)
        case .sky: (name, rgb) = (L("晴空蓝"), 0x89B8FF)
        case .lavender: (name, rgb) = (L("香芋紫"), 0xC2A1F7)
        case .honey: (name, rgb) = (L("奶油黄"), 0xFFD371)
        case .rose: (name, rgb) = (L("莓果粉"), 0xFF98B6)
        case .aqua: (name, rgb) = (L("冰川青"), 0x74D7E8)
        case .lime: (name, rgb) = (L("青柠绿"), 0xB9DE7B)
        }
        return (name, NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                              green: CGFloat((rgb >> 8) & 255) / 255,
                              blue: CGFloat(rgb & 255) / 255, alpha: 1))
    }
}

struct ToolCardLayout {
    static let standardContentWidth = 300
    static let standardContentHeight = 360
    static let narrowContentWidth = 240
    static let emptyHeight: CGFloat = 110
    static let contentInset: CGFloat = 1
    static let accentDepth: CGFloat = 3.5
    static let padding: CGFloat = 10
    static let gap: CGFloat = 30
    static var cardHeight: CGFloat { CGFloat(standardContentHeight) + 2 * contentInset + accentDepth }
    static var preferredWidth: CGFloat { CGFloat(standardContentWidth) + 2 * contentInset }
    static var minimumWidth: CGFloat { CGFloat(narrowContentWidth) + 2 * contentInset }

    static func preferredDeckWidth(for toolCount: Int) -> CGFloat {
        let count = CGFloat(max(1, toolCount))
        return count * preferredWidth + (count - 1) * gap + 2 * padding
    }

    static func columns(_ count: Int, width: CGFloat) -> Int {
        let capacity = max(1, Int((width - 2 * padding + gap) / (minimumWidth + gap)))
        return min(capacity, (5...6).contains(count) ? 3 : min(4, max(1, count)))
    }

    static func panelSize(count: Int, available: NSSize) -> NSSize {
        let cols = columns(count, width: available.width)
        let rows = (count + cols - 1) / cols
        // The toolbar lives in the shared row gap. Only the last row needs a trailing gap.
        let height = rows == 0 ? emptyHeight : CGFloat(rows) * (cardHeight + gap)
        return NSSize(width: min(available.width, preferredDeckWidth(for: cols)),
                      height: min(available.height, height + 2 * padding))
    }

    static func frames(count: Int, viewport: NSSize) -> [NSRect] {
        let cols = columns(count, width: viewport.width)
        let width = cardWidth(toolCount: cols, viewportWidth: viewport.width)
        let available = viewport.height - 2 * padding
        let half = floor((available / 2 - gap - accentDepth)) + accentDepth
        let height = min(cardHeight, count > cols && half >= 302 + accentDepth ? half : max(1, available - gap))
        return (0..<count).map { index in
            let column = index % cols
            let rowCount = min(cols, count - index + column)
            let left = floor((viewport.width - CGFloat(rowCount) * (width + gap) + gap) / 2)
            return NSRect(x: left + CGFloat(column) * (width + gap),
                          y: padding + CGFloat(index / cols) * (height + gap), width: width, height: height)
        }
    }

    static func cardWidth(toolCount: Int, viewportWidth: CGFloat) -> CGFloat {
        let count = CGFloat(max(1, toolCount))
        let available = max(1, viewportWidth - 2 * padding)
        let fitted = (available - (count - 1) * gap) / count
        return min(available, preferredWidth, max(minimumWidth, fitted)).rounded(.down)
    }
}

private final class DashboardGrid: NSView {
    override var isFlipped: Bool { true }
}

final class ToolPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

final class PanelContent: NSView {
    let addTools = NSButton(title: L("打开设置"), target: nil, action: nil)
    private let scroll = NSScrollView()
    private let row = DashboardGrid()
    var setRefreshOnOpen: ((UUID, Bool) -> Void)?
    var requestSession: ((UUID) -> WebSession?)?
    private var prepared = Set<UUID>()
    private var visibleIDs = Set<UUID>()
    private var updating = false
    private var scrollingUntil: TimeInterval = 0
    private let emptyCard = CardSurface()
    private let emptyHint = NSTextField(labelWithString: L("添加网站后，可从刘海快速打开。"))
    private var cards: [UUID: ToolCardView] = [:]
    private var order: [UUID] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        emptyCard.wantsLayer = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .none
        scroll.documentView = row
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(viewportChanged),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        emptyHint.textColor = .secondaryLabelColor
        emptyHint.alignment = .center
        addTools.bezelStyle = .rounded
        emptyCard.addSubview(emptyHint)
        emptyCard.addSubview(addTools)
        addSubview(scroll)
        addSubview(emptyCard)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    private var configuredTools: [WebTool] = []
    private var configuredTransparency: Double?
    private var lastPointer: NSPoint?

    func invalidateConfiguration(keeping sessions: [UUID: WebSession]) {
        configuredTools.removeAll()
        configuredTransparency = nil
        for (id, card) in cards where sessions[id] == nil { card.connect(nil) }
    }

    func present(_ tools: [WebTool], sessions: [UUID: WebSession], transparency: Double) {
        updating = true
        lastPointer = nil
        if configuredTransparency != transparency || configuredTools != tools {
            configuredTools = tools
            configuredTransparency = transparency
            let visibleIDs = Set(tools.map(\.id))
            for id in cards.keys.filter({ !visibleIDs.contains($0) }) {
                cards.removeValue(forKey: id)?.removeFromSuperview()
            }
            order = tools.map(\.id)
            for tool in tools {
                let card: ToolCardView
                if let existing = cards[tool.id] {
                    card = existing
                } else {
                    card = ToolCardView()
                    cards[tool.id] = card
                    row.addSubview(card)
                }
                card.setGlass(transparency)
                card.accent = tool.accent ?? .peach
                card.configureRefresh(tool.refreshOnOpen) { [weak self, id = tool.id] enabled in
                    self?.setRefreshOnOpen?(id, enabled)
                }
                card.present(name: tool.displayName, session: sessions[tool.id])
            }
            scroll.isHidden = tools.isEmpty
            emptyCard.isHidden = !tools.isEmpty
            needsLayout = true
        } else {
            for id in visibleIDs { cards[id]?.resetControls() }
        }
        layoutSubtreeIfNeeded()
        if scroll.contentView.bounds.origin != .zero {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        prepared.removeAll(keepingCapacity: true)
        self.visibleIDs.removeAll(keepingCapacity: true)
        scrollingUntil = 0
        updating = false
        refreshViewport()
    }

    @objc private func viewportChanged() {
        guard !updating, window?.isVisible == true else { return }
        lastPointer = nil
        scrollingUntil = ProcessInfo.processInfo.systemUptime + 0.14
        refreshViewport(force: false)
    }

    func refreshViewport(force: Bool = true) {
        guard !updating else { return }
        let viewport = scroll.contentView.bounds
        let ids = order.filter { id in
            guard let card = cards[id] else { return false }
            return viewport.intersects(NSRect(x: card.frame.minX, y: card.frame.minY, width: card.frame.width,
                                              height: max(0, card.frame.height - ToolCardLayout.gap)))
        }
        let next = Set(ids)
        if !force && next == visibleIDs { return }
        for id in visibleIDs.subtracting(next) {
            cards[id]?.stopLoadingAnimation()
            cards[id]?.trackPointer(NSPoint(x: -1, y: -1))
        }
        visibleIDs = next
        for id in ids {
            if prepared.insert(id).inserted, let session = requestSession?(id) {
                cards[id]?.connect(session)
            } else {
                cards[id]?.updateStatus()
            }
        }
    }

    private let entranceKey = "deckEntrance"

    private var entranceRevision = 0
    private struct Entrance: Hashable {
        let dx: CGFloat
        let flipped: Bool
        let duration: Double
    }
    private var entranceAnimations: [Entrance: CAAnimationGroup] = [:]

    func cancelEntrance() {
        entranceRevision &+= 1
        emptyCard.layer?.removeAnimation(forKey: entranceKey)
        for card in cards.values {
            card.layer?.removeAnimation(forKey: entranceKey)
            card.deferPreview = false
            card.stopLoadingAnimation()
        }
    }

    func beginEntrance(fast: Bool) {
        cancelEntrance()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        layoutSubtreeIfNeeded()
        let revision = entranceRevision
        let viewport = scroll.contentView.bounds
        let visible = order.filter { visibleIDs.contains($0) }.compactMap { cards[$0] }
        let views: [NSView] = order.isEmpty ? [emptyCard] : visible
        let light = ProcessInfo.processInfo.isLowPowerModeEnabled || visible.count > 5
        if entranceAnimations.count > 12 { entranceAnimations.removeAll(keepingCapacity: true) }
        // Keep WebKit at its final size. Animate only the presentation layer.
        for view in views {
            guard let layer = view.layer else { continue }
            let dx = order.isEmpty ? 0 : viewport.midX - view.frame.midX
            let delay = (fast || light) ? 0 : min(0.075, Double(abs(dx)) * 0.00012) + (view.frame.minY > 20 ? 0.05 : 0)
            let duration = light ? 0.21 : (fast ? 0.22 : 0.34)
            let key = Entrance(dx: light ? 0 : dx, flipped: view.isFlipped, duration: duration)
            let group: CAAnimationGroup
            if let cached = entranceAnimations[key] {
                group = cached
            } else {
                let motion = CAKeyframeAnimation(keyPath: "transform")
                func pose(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) -> NSValue {
                    let move = CATransform3DMakeTranslation(x, view.isFlipped ? -y : y, 0)
                    return NSValue(caTransform3D: CATransform3DScale(move, scale, scale, 1))
                }
                if light {
                    motion.values = [pose(0, 18, 1), pose(0, 0, 1)]
                    motion.timingFunctions = [CAMediaTimingFunction(name: .easeOut)]
                } else {
                    motion.values = [pose(dx * 0.19, 67, 0.82), pose(0, -3, 1.008), pose(0, 0, 1)]
                    motion.keyTimes = [0, 0.72, 1]
                    motion.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.28, 1),
                                              CAMediaTimingFunction(name: .easeInEaseOut)]
                }
                motion.duration = duration
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = duration * 0.52
                group = CAAnimationGroup()
                group.animations = [motion, fade]
                group.duration = duration
                group.fillMode = .backwards
                entranceAnimations[key] = group
            }
            // CALayer copies the animation, including its per-card start time.
            group.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
            guard let card = view as? ToolCardView, card.needsPreview else {
                layer.add(group, forKey: entranceKey)
                continue
            }
            card.deferPreview = true
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak view] in
                guard self?.entranceRevision == revision, let card = view as? ToolCardView else { return }
                card.deferPreview = false
                card.updateStatus()
            }
            layer.add(group, forKey: entranceKey)
            CATransaction.commit()
        }
    }

    func trackPointer(_ point: NSPoint) {
        let scrolling = ProcessInfo.processInfo.systemUptime < scrollingUntil
        if !scrolling && lastPointer == point { return }
        lastPointer = scrolling ? nil : point
        for id in visibleIDs {
            guard let card = cards[id] else { continue }
            let local = scrolling ? NSPoint(x: -1, y: -1) : card.convert(point, from: nil)
            card.trackPointer(local)
        }
    }

    var canScroll: Bool { row.bounds.height > scroll.contentView.bounds.height }

    func scrollDashboard(by delta: CGFloat, from id: UUID) {
        guard window?.isVisible == true, visibleIDs.contains(id), delta.isFinite else { return }
        let clip = scroll.contentView
        let limit = row.bounds.height - clip.bounds.height
        guard limit > 0 else { return }
        clip.scroll(to: NSPoint(x: 0, y: min(limit, max(0, clip.bounds.minY + delta))))
        scroll.reflectScrolledClipView(clip)
    }

    func updateStatus(for id: UUID) {
        lastPointer = nil
        if visibleIDs.contains(id) { cards[id]?.updateStatus() }
    }

    override func layout() {
        super.layout()
        let padding = ToolCardLayout.padding
        let height = max(1, bounds.height - 2 * padding)
        if order.isEmpty {
            emptyCard.frame = bounds.insetBy(dx: padding, dy: padding)
            emptyHint.frame = NSRect(x: 10, y: height / 2 + 3, width: max(1, emptyCard.bounds.width - 20), height: 20)
            addTools.frame = NSRect(x: emptyCard.bounds.midX - 47, y: height / 2 - 31, width: 94, height: 28)
            return
        }
        scroll.frame = bounds
        let frames = ToolCardLayout.frames(count: order.count, viewport: bounds.size)
        row.setFrameSize(NSSize(width: bounds.width, height: max(bounds.height, (frames.last?.maxY ?? 0) + ToolCardLayout.gap + padding)))
        for (id, frame) in zip(order, frames) {
            // Include the gap in hit testing so the pointer can reach the toolbar.
            cards[id]?.frame = NSRect(x: frame.minX, y: frame.minY, width: frame.width,
                                      height: frame.height + ToolCardLayout.gap)
        }
    }
}

private final class RefreshToggle: NSButton {
    override init(frame: NSRect) {
        super.init(frame: frame)
        title = ""
        isBordered = false
        imagePosition = .imageOnly
        setButtonType(.toggle)
        setAccessibilityLabel(L("展开时自动刷新"))
        setAccessibilityRole(.checkBox)
        updateAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let activeIcon = icon(enabled: true)
    private static let inactiveIcon = icon(enabled: false)

    private static func icon(enabled: Bool) -> NSImage {
        let icon = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setLineWidth(1.15)
            // Rotate the same arc and arrowhead to keep both halves symmetric.
            context.saveGState()
            context.translateBy(x: 8, y: 8)
            for _ in 0..<2 {
                context.addArc(center: .zero, radius: 6, startAngle: -.pi * 0.82,
                               endAngle: 0, clockwise: false)
                context.move(to: CGPoint(x: 4, y: -2))
                context.addLine(to: CGPoint(x: 6, y: 0))
                context.addLine(to: CGPoint(x: 7.5, y: -2))
                context.strokePath()
                context.rotate(by: .pi)
            }
            context.restoreGState()
            context.move(to: CGPoint(x: 5.8, y: 10.2))
            context.addLine(to: CGPoint(x: 8, y: 5.4))
            context.addLine(to: CGPoint(x: 10.2, y: 10.2))
            context.move(to: CGPoint(x: 6.5, y: 8.8))
            context.addLine(to: CGPoint(x: 9.5, y: 8.8))
            context.strokePath()
            if !enabled {
                // Clear a thin gap around the slash, preserving the glass underneath.
                context.move(to: CGPoint(x: 2, y: 2))
                context.addLine(to: CGPoint(x: 14, y: 14))
                guard let slash = context.path else { return false }
                context.setBlendMode(.clear)
                context.setLineWidth(3)
                context.strokePath()
                context.setBlendMode(.normal)
                context.setLineWidth(1.25)
                context.addPath(slash)
                context.strokePath()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }

    func updateAppearance() {
        let enabled = state == .on
        image = enabled ? Self.activeIcon : Self.inactiveIcon
        contentTintColor = enabled ? NSColor(srgbRed: 0.02, green: 0.34, blue: 0.43, alpha: 1)
                                   : NSColor(white: 0.26, alpha: 1)
        toolTip = enabled ? L("展开时自动刷新已开启，点击关闭") : L("展开时自动刷新已关闭，点击开启")
    }
}

private final class ToolCardView: NSView {
    private let edge = CAShapeLayer()
    var accent: CardAccent = .peach {
        didSet { edge.fillColor = accent.swatch.color.cgColor }
    }
    private let surface = NSVisualEffectView()
    private let tint = NSView()
    private let controls = NSVisualEffectView()
    private var showingControls = false
    private var pointerInPage = false
    private let page = NSView()
    private let preview = NSImageView()
    private let spinner = NSProgressIndicator()
    private let loading = NSTextField(labelWithString: L("正在加载…"))
    private let errorBar = NSTextField(wrappingLabelWithString: "")
    private let back = NSButton()
    private let home = NSButton()
    private let reload = NSButton()
    private let autoRefresh = RefreshToggle(frame: .zero)
    private var refreshChanged: ((Bool) -> Void)?
    private weak var session: WebSession?
    private weak var installedView: NSView?
    private var previewRevision: Int?
    private var captureInProgress: Int?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.21
        layer?.shadowRadius = 4
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        edge.actions = ["path": NSNull(), "fillColor": NSNull()]
        layer?.addSublayer(edge)
        prepareGlass(surface, radius: 18)
        tint.wantsLayer = true
        tint.layer?.cornerRadius = 18
        tint.layer?.cornerCurve = .continuous
        surface.material = .menu
        page.wantsLayer = true
        page.layer?.cornerRadius = 17
        page.layer?.masksToBounds = true
        controls.alphaValue = 0
        controls.isHidden = true
        preview.wantsLayer = true
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.setAccessibilityElement(false)
        preview.isHidden = true
        loading.alignment = .center
        loading.textColor = .secondaryLabelColor
        loading.isHidden = true
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.appearance = NSAppearance(named: .aqua)
        loading.appearance = spinner.appearance
        configure(back, symbol: "chevron.left", label: L("返回"), action: #selector(goBack))
        configure(home, symbol: "house", label: L("首页"), action: #selector(goHome))
        configure(reload, symbol: "arrow.clockwise", label: L("刷新"), action: #selector(reloadPage))
        autoRefresh.target = self
        autoRefresh.action = #selector(toggleRefresh)
        errorBar.backgroundColor = .windowBackgroundColor
        errorBar.drawsBackground = true
        errorBar.textColor = .secondaryLabelColor
        errorBar.alignment = .center
        errorBar.maximumNumberOfLines = 3
        errorBar.isHidden = true
        for view in [preview, loading, spinner, errorBar] { page.addSubview(view) }
        for view in [surface, tint, page, controls] { addSubview(view) }
        prepareGlass(controls, radius: 13)
        controls.material = .popover
        controls.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.68).cgColor
        for (index, button) in [back, home, reload, autoRefresh].enumerated() {
            button.frame = NSRect(x: 3 + index * 32, y: 0, width: 32, height: 26)
            if button !== autoRefresh {
                button.image = button.image?.withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
            }
            controls.addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configureRefresh(_ enabled: Bool, onChange: @escaping (Bool) -> Void) {
        autoRefresh.state = enabled ? .on : .off
        autoRefresh.updateAppearance()
        refreshChanged = onChange
    }

    @objc private func toggleRefresh() {
        autoRefresh.updateAppearance()
        refreshChanged?(autoRefresh.state == .on)
    }

    func present(name: String, session: WebSession?) {
        page.setAccessibilityLabel(name)
        connect(session)
    }

    func connect(_ session: WebSession?) {
        self.session = session
        let nextView = session?.view
        if installedView !== nextView {
            displayed = nil
            installedView?.removeFromSuperview()
            installedView = nextView
            preview.image = nil
            previewRevision = nil
            captureInProgress = nil
            if let view = nextView {
                view.frame = page.bounds
                view.autoresizingMask = [.width, .height]
                page.addSubview(view, positioned: .below, relativeTo: preview)
            }
        }
        updateStatus()
    }

    private struct DisplayState: Equatable {
        let preparing: Bool
        let error: String?
        let cached: Bool
        let back: Bool
        let home: Bool
        let connected: Bool
        let spinning: Bool
    }
    private var displayed: DisplayState?

    func updateStatus() {
        let preparing = session?.isPreparing == true
        let error = session?.error
        let showCachedPage = preview.image != nil && (preparing || error != nil)
        let covered = preparing || showCachedPage
        let initialLoad = preparing && !showCachedPage
        let state = DisplayState(preparing: preparing, error: error, cached: showCachedPage,
            back: session?.view.canGoBack ?? false, home: session?.homeURL != nil, connected: session != nil,
            spinning: initialLoad && window?.isVisible == true && !visibleRect.isEmpty)
        defer { if !preparing, error == nil { cachePreviewIfNeeded() } }
        guard state != displayed else { return }
        displayed = state
        // Only soften the cached snapshot. Keep the live page and error text sharp.
        if preparing && showCachedPage {
            if preview.contentFilters.isEmpty,
               let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.4]) {
                preview.contentFilters = [blur]
            }
        } else if !preview.contentFilters.isEmpty {
            preview.contentFilters = []
        }
        // Keep the cached image non-interactive, including transparent areas.
        if covered {
            page.layer?.removeAnimation(forKey: "revealPage")
            pointerInPage = false
        } else if (!preview.isHidden || !loading.isHidden), error == nil,
                  window?.isVisible == true, !visibleRect.isEmpty,
                  !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let reveal = CATransition()
            reveal.type = .fade
            reveal.duration = 0.14
            page.layer?.add(reveal, forKey: "revealPage")
        }
        // Keep WebKit in the view hierarchy so frame callbacks can run under the cover.
        session?.view.alphaValue = covered ? 0 : 1
        if state.spinning {
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
        }
        preview.isHidden = !showCachedPage
        loading.isHidden = !initialLoad
        errorBar.stringValue = error.map { L("加载失败 · %1$@", $0) } ?? ""
        errorBar.isHidden = preparing || error == nil
        back.isEnabled = !preparing && state.back
        home.isEnabled = session?.homeURL != nil
        reload.isEnabled = !preparing && session != nil
    }

    func stopLoadingAnimation() {
        guard displayed?.spinning == true else { return }
        displayed = nil
        spinner.stopAnimation(nil)
    }

    var deferPreview = false
    var needsPreview: Bool {
        guard let session else { return false }
        return session.isPreparing || session.view.isLoading || previewRevision != session.documentRevision
    }

    private func cachePreviewIfNeeded() {
        guard !deferPreview, captureInProgress == nil else { return }
        guard let session, !session.view.isLoading, session.documentRevision > 0,
              window?.isVisible == true, !visibleRect.isEmpty, !session.view.bounds.isEmpty else { return }
        let revision = session.documentRevision
        guard previewRevision != revision else { return }
        captureInProgress = revision
        let configuration = WKSnapshotConfiguration()
        // The preview is blurred during refresh. One pixel per point is sufficient.
        configuration.snapshotWidth = NSNumber(value: Double(session.view.bounds.width / (window?.backingScaleFactor ?? 1)))
        session.view.takeSnapshot(with: configuration) { [weak self, weak session] image, _ in
            guard let self, let session, self.session === session, self.captureInProgress == revision else { return }
            self.captureInProgress = nil
            guard !session.isPreparing, session.error == nil else { return }
            guard session.documentRevision == revision else {
                self.cachePreviewIfNeeded()
                return
            }
            guard let image else { return }
            image.size = session.view.bounds.size
            self.preview.image = image
            self.previewRevision = revision
        }
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let height = bounds.height
        let footer = ToolCardLayout.gap + ToolCardLayout.accentDepth
        surface.frame = NSRect(x: 0, y: footer, width: width, height: max(1, height - footer))
        // A tapered lip outside the web viewport, ending at the two lower tangents.
        let box = surface.frame
        let r = min(18, box.width / 2, box.height / 2)
        let y = box.minY, w = box.width, depth = ToolCardLayout.accentDepth
        let lip = CGMutablePath()
        lip.move(to: CGPoint(x: 0, y: y + r))
        lip.addCurve(to: CGPoint(x: r, y: y - depth), control1: CGPoint(x: 0, y: y + 2),
                     control2: CGPoint(x: r * 0.28, y: y - depth))
        lip.addLine(to: CGPoint(x: w - r, y: y - depth))
        lip.addCurve(to: CGPoint(x: w, y: y + r), control1: CGPoint(x: w - r * 0.28, y: y - depth),
                     control2: CGPoint(x: w, y: y + 2))
        lip.addArc(tangent1End: CGPoint(x: w, y: y), tangent2End: CGPoint(x: w - r, y: y), radius: r)
        lip.addLine(to: CGPoint(x: r, y: y))
        lip.addArc(tangent1End: CGPoint(x: 0, y: y), tangent2End: CGPoint(x: 0, y: y + r), radius: r)
        lip.closeSubpath()
        edge.path = lip
        layer?.shadowPath = CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)
        tint.frame = surface.frame
        let inset = ToolCardLayout.contentInset
        page.frame = surface.frame.insetBy(dx: inset, dy: inset)
        let viewportHeight = page.bounds.height
        let toolbarWidth = autoRefresh.frame.maxX + 3
        controls.frame = NSRect(x: floor((width - toolbarWidth) / 2), y: (ToolCardLayout.gap - 26) / 2,
                                width: toolbarWidth, height: 26)
        session?.view.frame = page.bounds
        preview.frame = page.bounds
        spinner.frame = NSRect(x: (page.bounds.width - 16) / 2,
                               y: viewportHeight / 2 + 4,
                               width: 16, height: 16)
        loading.frame = NSRect(x: 12, y: viewportHeight / 2 - 25, width: max(1, width - 26), height: 20)
        errorBar.frame = NSRect(x: 10, y: max(0, viewportHeight - 47), width: max(1, width - 22), height: 41)
    }

    private func prepareGlass(_ glass: NSVisualEffectView, radius: CGFloat) {
        glass.material = .underWindowBackground
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .aqua)
        glass.wantsLayer = true
        glass.layer?.cornerRadius = radius
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.72).cgColor
    }

    func setGlass(_ transparency: Double) {
        // Keep the backdrop at full strength so unblurred desktop pixels never bleed through.
        let amount = CGFloat(transparency)
        tint.layer?.backgroundColor = NSColor.white.withAlphaComponent(pow(1 - amount / 0.8, 3)).cgColor
        resetControls()
    }

    func resetControls() {
        pointerInPage = false
        guard showingControls || !controls.isHidden else { return }
        showingControls = false
        controls.isHidden = true
        controls.alphaValue = 0
    }

    func trackPointer(_ point: NSPoint) {
        let inside = page.frame.contains(point) && visibleRect.contains(point)
        if inside && !pointerInPage, let window, let web = session?.view, web.alphaValue > 0 {
            pointerInPage = true
            window.makeKey()
            // Preserve WebKit's own responder when editing a field inside this card.
            if (window.firstResponder as? NSView)?.isDescendant(of: web) != true {
                window.makeFirstResponder(web)
            }
            // A panel can appear under a stationary pointer before WebKit receives a move.
            if let move = NSEvent.mouseEvent(with: .mouseMoved, location: convert(point, to: nil),
                                            modifierFlags: NSEvent.modifierFlags,
                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: window.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 0, pressure: 0) {
                window.sendEvent(move)
            }
        } else if !inside {
            pointerInPage = false
        }
        let show = visibleRect.contains(point) && (surface.frame.contains(point) || (showingControls && bounds.contains(point)))
        guard show != showingControls else { return }
        showingControls = show
        if show { controls.isHidden = false }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.12
            controls.animator().alphaValue = show ? 1 : 0
        } completionHandler: { [weak self] in
            guard let self, !self.showingControls else { return }
            self.controls.isHidden = true
        }
    }

    @objc private func goBack() { session?.view.goBack() }
    @objc private func goHome() { session?.goHome() }
    @objc private func reloadPage() { session?.reload() }

    private func configure(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = .labelColor
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.target = self
        button.action = action
    }
}

private final class CardSurface: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 17, yRadius: 17)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor.windowBackgroundColor.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.separatorColor.withAlphaComponent(0.42).setStroke()
        path.lineWidth = 0.75
        path.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
