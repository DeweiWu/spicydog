import AppKit
import SwiftUI

private final class DesktopShade: NSPanel {
    var dismiss: (() -> Void)?
    override var canBecomeKey: Bool { false }
    override func mouseDown(with event: NSEvent) { dismiss?() }
    override func rightMouseDown(with event: NSEvent) { dismiss?() }
}

@MainActor
final class ToolApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store: ConfigurationStore
    private let panel: ToolPanel
    private let content: PanelContent
    private let shade = DesktopShade(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: true)
    private var activeTools: [UUID: WebTool] = [:]
    private let hotKey = ShortcutRegistration()
    private let notchFeedback = NotchFeedback()
    private let mascot = NotchMascot()
    private var shortcutWarning: String?
    private var sessions: [UUID: WebSession] = [:]
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var settingsFocusTask: Task<Void, Never>?
    private var pointerTimer: Timer?
    private var hoverScreenFrame: NSRect?
    private var hoverSince: TimeInterval?
    private var leaveSince: TimeInterval?
    private var waitingForPanelEntry = false
    private var hoverBlocked = false
    private var pointerWasDown = false
    private var idlePointer: NSPoint?
    private var activeTrigger: NotchHoverRegion?
    private var activeDisplay: CGDirectDisplayID?
    private var observedScreenChanges: NSObjectProtocol?

    init(store: ConfigurationStore = ConfigurationStore()) {
        self.store = store
        let frame = NSRect(x: 0, y: 0, width: ToolCardLayout.preferredDeckWidth(for: 1),
                           height: ToolCardLayout.cardHeight + 2 * ToolCardLayout.padding)
        panel = ToolPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        content = PanelContent(frame: frame)
        super.init()
        panel.contentView = content
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.acceptsMouseMovedEvents = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        shade.isOpaque = false
        shade.backgroundColor = NSColor.black.withAlphaComponent(0.36)
        shade.hasShadow = false
        shade.hidesOnDeactivate = false
        shade.isReleasedWhenClosed = false
        shade.collectionBehavior = panel.collectionBehavior
        shade.level = NSWindow.Level(rawValue: panel.level.rawValue - 1)
        shade.dismiss = { [weak self] in self?.hidePanel() }
        content.setRefreshOnOpen = { [weak self] id, enabled in
            guard let self else { return }
            var config = store.value
            guard let index = config.tools.firstIndex(where: { $0.id == id }) else { return }
            config.tools[index].refreshOnOpen = enabled
            store.update(config)
            activeTools[id]?.refreshOnOpen = enabled
            NotificationCenter.default.post(name: .cardRefreshChanged, object: config.tools[index])
        }
        content.requestSession = { [weak self] id in self?.prepareSession(id) }
        panel.onEscape = { [weak self] in self?.hidePanel() }

        connect(content.addTools, to: #selector(openSettings))
    }

    @objc private func checkAppUpdate() { AppUpdate.shared.check() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppBrand.configureDockIcon()
        configureMenus()
        AppUpdate.shared.start()
        checkPlugins()
        Timer.scheduledTimer(withTimeInterval: 21600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPlugins() }
        }
        hotKey.onPress = { [weak self] in self?.togglePanel() }
        if !hotKey.apply(store.value.panel.shortcut) {
            shortcutWarning = L("快捷键注册失败，可能已被系统或其他应用占用。")
        }
        updatePolling()
        configureMascot()
        observedScreenChanges = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenConfigurationChanged() }
        }
    }

    private var checkingPlugins = false
    private var deferredInstall = false
    private func checkPlugins() {
        let sources = store.value.trackedSources
        guard !checkingPlugins, !sources.isEmpty else { return }
        checkingPlugins = true
        Task {
            defer {
                checkingPlugins = false
                if deferredInstall && settingsWindow == nil {
                    deferredInstall = false
                    checkPlugins()
                }
            }
            for repo in sources {
                guard store.value.trackedSources.contains(repo) else { continue }
                let previous = store.value.snapshots[repo]?.checked
                do {
                    let listing = try await Catalog.resolve(repo)
                    guard store.value.trackedSources.contains(repo),
                          store.value.snapshots[repo]?.checked == previous else { continue }
                    var state = store.value
                    state.record(listing)
                    store.update(state)
                    NotificationCenter.default.post(name: .catalogChecked, object: listing)
                    Task.detached(priority: .utility) { listing.saveCache() }
                    guard state.tools.contains(where: { tool in
                        guard let link = tool.origin else { return false }
                        return link.repository == repo && link.subscribed && state.hasUpdate(link)
                    }) else { continue }
                    // Avoid replacing scripts underneath an open editor.
                    if settingsWindow != nil { deferredInstall = true; continue }
                    var ready = listing
                    try await ready.prepareUpdates(state.tools)
                    if settingsWindow != nil { deferredInstall = true; continue }
                    var latest = store.value
                    guard latest.trackedSources.contains(repo),
                          latest.snapshots[repo] == state.snapshots[repo] else { continue }
                    ready.apply(to: &latest)
                    if latest.tools != store.value.tools { applyConfiguration(latest) }
                    else { store.update(latest) }
                } catch {
                    // A failed source keeps its last successful snapshot.
                    continue
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pointerTimer?.invalidate()
        hotKey.stop()
        if let observedScreenChanges { NotificationCenter.default.removeObserver(observedScreenChanges) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    private var statusFrame: NSRect? {
        guard let button = statusItem?.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    private func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    private func notchTrigger(_ screen: NSScreen) -> NotchHoverRegion? {
        NotchHoverRegion(screen: screen.frame, topInset: screen.safeAreaInsets.top,
                         left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea,
                         allowFlatScreen: store.value.panel.hoverOnFlatScreens == true)
    }

    private func configureMascot() {
        idlePointer = nil
        let preferences = store.value.panel
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 && notchTrigger($0) != nil }
        let enabled = preferences.hoverEnabled && (preferences.notchMascot ?? true)
        let notch = screen.flatMap { notchTrigger($0)?.bounds }
        mascot.configure(screen: enabled ? screen : nil, notch: notch,
                         tools: store.value.tools.filter(\.enabled).count,
                         concealed: panel.isVisible && activeTrigger?.bounds == notch)
    }

    private func updatePolling() {
        let active = panel.isVisible || hoverSince != nil
        if !active && !store.value.panel.hoverEnabled {
            pointerTimer?.invalidate()
            pointerTimer = nil
            return
        }
        let interval: TimeInterval = active ? 0.04 : 0.10
        guard pointerTimer?.timeInterval != interval else { return }
        pointerTimer?.invalidate()
        let timer = Timer(timeInterval: interval, target: self, selector: #selector(pollPointer),
                          userInfo: nil, repeats: true)
        timer.tolerance = active ? 0.004 : 0.02
        timer.fireDate = Date(timeIntervalSinceNow: interval)
        pointerTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func pollPointer() {
        defer { updatePolling() }
        if !panel.isVisible && hoverSince == nil && !store.value.panel.hoverEnabled { return }
        let point = NSEvent.mouseLocation
        let isDown = NSEvent.pressedMouseButtons != 0
        // No screen queries while the pointer rests outside the trigger.
        if !panel.isVisible, hoverSince == nil, !hoverBlocked, settingsWindow == nil,
           !isDown, !pointerWasDown, idlePointer == point { return }
        idlePointer = nil
        let time = ProcessInfo.processInfo.systemUptime
        let didPress = isDown && !pointerWasDown
        pointerWasDown = isDown
        let preferences = store.value.panel

        if panel.isVisible {
            if panel.attachedSheet != nil {
                leaveSince = nil
                return
            }
            content.trackPointer(panel.mouseLocationOutsideOfEventStream)
            if panel.frame.contains(point) {
                waitingForPanelEntry = false
                leaveSince = nil
            } else if didPress && statusFrame?.contains(point) != true {
                hidePanel()
            } else if activeTrigger.map({ mascot.glowBounds($0.bounds).contains(point) || $0.contains(point) }) == true || waitingForPanelEntry {
                leaveSince = nil
            } else if preferences.autoHide {
                if leaveSince == nil { leaveSince = time }
                if let leaveSince, time - leaveSince >= preferences.hideDelay { hidePanel() }
            }
            return
        }

        let pointerOverSettings = settingsWindow.map { $0.isVisible && $0.frame.contains(point) } ?? false
        guard preferences.hoverEnabled, !pointerOverSettings,
              let screen = NSScreen.screens.first(where: { notchTrigger($0)?.contains(point) == true || mascot.contains(point, on: $0) }) else {
            if !pointerOverSettings { idlePointer = point }
            hoverBlocked = false
            if hoverSince != nil {
                notchFeedback.cancel()
                mascot.cancelHover()
            }
            hoverSince = nil
            hoverScreenFrame = nil
            return
        }
        guard !hoverBlocked, !isDown else {
            if hoverSince != nil {
                notchFeedback.cancel()
                mascot.cancelHover()
            }
            hoverSince = nil
            return
        }
        if hoverScreenFrame != screen.frame || hoverSince == nil {
            hoverScreenFrame = screen.frame
            hoverSince = time
            if let trigger = notchTrigger(screen) {
                let lowerEdge = screen.frame.maxY - screen.safeAreaInsets.top
                mascot.anticipate(on: screen, delay: preferences.hoverDelay)
                let glow = mascot.glowBounds(trigger.bounds)
                notchFeedback.begin(at: glow, edgeY: lowerEdge,
                                    delay: preferences.hoverDelay)
            }
            prepareCards(on: screen)
        }
        if let hoverSince, time - hoverSince >= preferences.hoverDelay {
            showPanel(on: screen, viaMenu: false)
        }
    }

    private func screenConfigurationChanged() {
        defer { configureMascot() }
        notchFeedback.cancel()
        hoverSince = nil
        guard panel.isVisible else { return }
        if let screen = NSScreen.screens.first(where: { displayID($0) == activeDisplay }) {
            position(on: screen)
            if shade.isVisible { shade.setFrame(screen.frame, display: true) }
            content.layoutSubtreeIfNeeded()
            for session in sessions.values { session.dashboardOverflow = content.canScroll }
            content.refreshViewport()
        } else {
            if panel.attachedSheet == nil { hidePanel() }
        }
    }

    private var copyFeedback: Task<Void, Never>?

    @objc private func copyScriptPrompt() {
        let copied = ScriptGenerationGuide.shared.copy()
        guard let button = statusItem?.button else { return }
        copyFeedback?.cancel()
        let label = copied ? L("提示词已复制，可粘贴给 AI") : L("复制失败，请重试")
        button.image = NSImage(systemSymbolName: copied ? "checkmark.circle.fill" : "exclamationmark.triangle", accessibilityDescription: label)
        button.toolTip = label
        copyFeedback = Task { @MainActor [weak button] in
            do { try await Task.sleep(nanoseconds: 1_600_000_000) } catch { return }
            button?.image = AppBrand.menuBarIcon()
            button?.toolTip = L("右键打开设置或复制 AI 脚本生成提示词")
        }
    }

    @objc private func statusClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp, let button = statusItem?.button {
            let menu = NSMenu()
            menu.addItem(withTitle: L("工具设置…"), action: #selector(openSettings), keyEquivalent: "").target = self
            menu.addItem(withTitle: panel.isVisible ? L("收起面板") : L("展开面板"),
                         action: #selector(togglePanel), keyEquivalent: "").target = self
            let copy = menu.addItem(withTitle: L("复制 AI 脚本生成提示词"), action: #selector(copyScriptPrompt), keyEquivalent: "")
            copy.target = self
            copy.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
            copy.toolTip = L("粘贴给 AI，补充目标网址和常用操作，即可生成工具卡脚本")
            menu.addItem(withTitle: L("检查更新…"), action: #selector(checkAppUpdate), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: AppBrand.name + " " + AppBrand.version, action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(withTitle: L("退出%1$@", AppBrand.name), action: #selector(NSApplication.terminate(_:)),
                         keyEquivalent: "").target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
            return
        }
        togglePanel()
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            hidePanel()
        } else {
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            if let screen = screen ?? NSScreen.main {
                if hoverScreenFrame != screen.frame || hoverSince == nil { prepareCards(on: screen) }
                showPanel(on: screen, viaMenu: true)
                updatePolling()
            }
        }
    }

    private func showPanel(on screen: NSScreen, viaMenu: Bool) {
        position(on: screen)
        waitingForPanelEntry = viaMenu
        leaveSince = nil
        hoverSince = nil
        content.beginEntrance(fast: store.value.panel.hoverDelay < 0.20)
        if store.value.panel.dimDesktop ?? true {
            shade.setFrame(screen.frame, display: true)
            shade.alphaValue = 1
            shade.orderFrontRegardless()
        }
        panel.orderFrontRegardless()
        mascot.drop(on: screen)
        content.refreshViewport()
        notchFeedback.end()
    }

    private func position(on screen: NSScreen) {
        activeDisplay = displayID(screen)
        activeTrigger = notchTrigger(screen)
        let visible = screen.visibleFrame
        let top = min(visible.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        let toolCount = store.value.tools.filter(\.enabled).count
        let size = ToolCardLayout.panelSize(count: toolCount, available: NSSize(
            width: max(1, visible.width - 32), height: max(1, floor(top - visible.minY - 16))))
        let width = size.width, height = size.height
        let center = activeTrigger?.bounds.midX ?? visible.midX
        let left = max(visible.minX + 6, min(center - width / 2, visible.maxX - width - 6))
        let frame = NSRect(x: left, y: top - height, width: width, height: height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    @objc private func hidePanel() {
        guard panel.attachedSheet == nil else { return }
        notchFeedback.cancel()
        shade.orderOut(nil)
        panel.orderOut(nil)
        mascot.restore()
        content.cancelEntrance()
        hoverBlocked = true
        hoverSince = nil
        leaveSince = nil
        waitingForPanelEntry = false
    }

    private func prepareCards(on screen: NSScreen) {
        position(on: screen)
        let enabled = store.value.tools.filter(\.enabled)
        activeTools = Dictionary(uniqueKeysWithValues: enabled.map { ($0.id, $0) })
        content.present(enabled, sessions: sessions, transparency: store.value.panel.transparency)
    }

    private func prepareSession(_ id: UUID) -> WebSession? {
        guard let tool = activeTools[id], let url = tool.url else { return nil }
        let existing = sessions[id]
        let session = existing ?? WebSession(tool: tool)
        if existing == nil {
            sessions[id] = session
            session.onStatusChange = { [weak self] in self?.content.updateStatus(for: id) }
            session.onScrollBoundary = { [weak self] delta in self?.content.scrollDashboard(by: delta, from: id) }
        }
        session.dashboardOverflow = content.canScroll
        session.refreshForPresentation(entryURL: url, firstOpen: existing == nil, refreshOnOpen: tool.refreshOnOpen)
        return session
    }

    @objc private func openSettings() {
        hidePanel()
        if let settingsWindow {
            presentSettings(settingsWindow)
            return
        }
        let editor = SettingsView(configuration: store.value, shortcutWarning: store.loadWarning ?? shortcutWarning, onSave: { [weak self] draft in
            self?.saveSettings(draft)
        })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 890, height: 650),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = L("%1$@设置", AppBrand.name)
        window.contentView = NSHostingView(rootView: editor)
        window.contentMinSize = NSSize(width: 760, height: 560)
        window.center()
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        settingsWindow = window
        presentSettings(window)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender !== settingsWindow || sender.attachedSheet == nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        finishSettingsFocus()
        settingsWindow = nil
        if deferredInstall && !checkingPlugins {
            deferredInstall = false
            checkPlugins()
        }
        DispatchQueue.main.async { [weak self] in
            window.contentView = nil
            // A new settings window may already have opened during close.
            guard let self, self.settingsWindow == nil else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func saveSettings(_ draft: Configuration) -> String? {
        if let loadWarning = store.loadWarning { return loadWarning }
        guard draft.panel.shortcut == store.value.panel.shortcut || hotKey.apply(draft.panel.shortcut) else {
            return L("快捷键注册失败，可能已被系统或其他应用占用。")
        }
        shortcutWarning = nil
        applyConfiguration(draft)
        return nil
    }

    private func applyConfiguration(_ draft: Configuration) {
        let previous = Dictionary(uniqueKeysWithValues: store.value.tools.map { ($0.id, $0) })
        let next = Dictionary(uniqueKeysWithValues: draft.tools.map { ($0.id, $0) })
        for id in Array(sessions.keys) {
            guard let old = previous[id], let new = next[id], new.enabled,
                  old.address == new.address, old.scripts.filter(\.enabled) == new.scripts.filter(\.enabled) else {
                sessions.removeValue(forKey: id)
                continue
            }
        }
        if previous != next {
            activeTools.removeAll()
            content.invalidateConfiguration(keeping: sessions)
        }
        store.update(draft)
        syncStatusItem()
        if panel.isVisible || hoverSince != nil { hidePanel() }
        configureMascot()
        updatePolling()
    }

    private func presentSettings(_ window: NSWindow) {
        // Request activation inside the menu action, while it is still a user event.
        finishSettingsFocus()
        let previousPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) {
            window.center()
        }
        // Bridge menu dismissal and Dock registration without pinning Settings.
        window.level = .floating
        settingsFocusTask = Task { @MainActor [weak self, weak window] in
            for delay in [50, 120, 250, 400] {
                do { try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000) }
                catch { return }
                guard let self, let window, self.settingsWindow === window else { return }
                let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
                if window.isMiniaturized || NSApp.isHidden ||
                    (frontPID != nil && frontPID != previousPID && frontPID != ProcessInfo.processInfo.processIdentifier) {
                    break
                }
                if NSApp.isActive && (window.attachedSheet ?? window).isKeyWindow { break }
                self.focusSettings(window, retry: true)
            }
            self?.finishSettingsFocus()
        }
        focusSettings(window)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard settingsFocusTask != nil, let window = settingsWindow, !window.isMiniaturized else { return }
        window.makeKeyAndOrderFront(nil)
        window.attachedSheet?.makeKey()
    }

    func applicationDidResignActive(_ notification: Notification) {
        finishSettingsFocus()
    }

    private func finishSettingsFocus() {
        guard let task = settingsFocusTask else { return }
        task.cancel()
        settingsFocusTask = nil
        settingsWindow?.level = .normal
    }

    private func focusSettings(_ window: NSWindow, retry: Bool = false) {
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        if !NSApp.isActive {
            if retry {
                NSRunningApplication.current.activate(options: [.activateAllWindows])
            } else if #available(macOS 14, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        window.attachedSheet?.makeKey()
    }

    private func connect(_ button: NSButton, to action: Selector) {
        button.target = self
        button.action = action
    }

    private func syncStatusItem() {
        guard store.value.panel.showMenuBarIcon ?? true else {
            copyFeedback?.cancel()
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        if let statusItem {
            statusItem.isVisible = true
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.isVisible = true
        if let button = item.button {
            button.image = AppBrand.menuBarIcon()
            button.toolTip = L("右键打开设置或复制 AI 脚本生成提示词")
            connect(button, to: #selector(statusClicked))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    private func configureMenus() {
        syncStatusItem()
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("工具设置…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: L("退出%1$@", AppBrand.name), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("编辑"))
        for (title, action, key) in [
            (L("撤销"), "undo:", "z"), (L("剪切"), "cut:", "x"), (L("复制"), "copy:", "c"),
            (L("粘贴"), "paste:", "v"), (L("全选"), "selectAll:", "a")
        ] {
            editMenu.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        editItem.submenu = editMenu
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}

@main
struct SpicyDog {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = ToolApp(store: ConfigurationStore())
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
