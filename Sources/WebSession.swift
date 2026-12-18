import AppKit
import WebKit

final class ToolWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        alphaValue == 0 ? nil : super.hitTest(point)
    }

    override var needsPanelToBecomeKey: Bool { true }
}

enum BrowserLinks {
    static func accepts(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else { return false }
        return (scheme == "http" || scheme == "https") && url.user == nil && url.password == nil
    }

    // Use WebKit's popup path so page scripts cannot bypass its user gesture checks.
    static let script = """
    (() => {
        const open = window.open.bind(window);
        window.SpicyDog = Object.freeze({
            openInBrowser(address) {
                let url;
                try { url = new URL(address, document.baseURI); } catch { return; }
                if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) return;
                open(url.href, '_blank', 'noopener,noreferrer');
            }
        });
    })();
    """
}

private final class ScrollBoundary: NSObject, WKScriptMessageHandler {
    var handle: ((CGFloat) -> Void)?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let dy = message.body as? Double, dy.isFinite else { return }
        handle?(CGFloat(dy))
    }

    // Observe wheel input in an isolated world. Leave nested lists in charge until their edge.
    static let script = """
    (() => {
        let pending = 0, frame = 0;
        window.addEventListener('wheel', e => {
            if (!globalThis.dashboardOverflow) return;
            if (!e.isTrusted || e.defaultPrevented || e.ctrlKey || !e.deltaY ||
                Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
            const root = document.scrollingElement;
            for (const el of e.composedPath()) {
                if (!(el instanceof Element)) continue;
                const end = el.scrollHeight - el.clientHeight;
                if (end <= 1 || (e.deltaY < 0 ? el.scrollTop <= 1 : el.scrollTop >= end - 1)) continue;
                const overflow = getComputedStyle(el).overflowY;
                if (/^(auto|scroll|overlay)$/.test(overflow) || (el === root && overflow === 'visible')) return;
            }
            pending += e.deltaY * (e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? innerHeight : 1);
            if (!frame) frame = requestAnimationFrame(() => {
                window.webkit.messageHandlers.dashboardScroll.postMessage(pending);
                pending = frame = 0;
            });
        }, {passive: true});
    })();
    """
}

enum MediaPlayback {
    // WebKit folds every media session into one state and reports paused when any
    // session is paused. A mixer can therefore be paused and audible at the same time:
    // asoftmurmur.com plays through several <audio> elements and leaves the rest paused.
    // A running AudioContext is included in that aggregate only when nothing else is paused.
    static func isAudible(webKit: WKMediaPlaybackState, page: Bool) -> Bool {
        webKit == .playing || page
    }
}

final class PresentationRefresh {
    enum Action: Equatable {
        case loadEntry
        case reloadFromOrigin
        case keepLivePage
    }

    private var epoch = 0
    private(set) var probing = false

    func invalidate() {
        epoch += 1
        probing = false
    }

    func refresh(canReuseDocument: Bool, preparing: Bool,
                 probe: (@escaping (Bool) -> Void) -> Void,
                 perform: @escaping (Action) -> Void) {
        guard !preparing, !probing else { return }
        guard canReuseDocument else {
            perform(.loadEntry)
            return
        }
        probing = true
        let epoch = self.epoch
        var delivered = false
        probe { [weak self] playing in
            guard let self, epoch == self.epoch, !delivered else { return }
            delivered = true
            self.probing = false
            perform(playing ? .keepLivePage : .reloadFromOrigin)
        }
    }
}

final class WebSession: NSObject, WKNavigationDelegate, WKUIDelegate {
    let view: WKWebView
    let homeURL: URL?
    private let boundary = ScrollBoundary()
    var dashboardOverflow = false {
        didSet {
            if dashboardOverflow != oldValue && view.url != nil { syncScrollMode() }
        }
    }
    private func syncScrollMode() {
        view.evaluateJavaScript("globalThis.dashboardOverflow = " + (dashboardOverflow ? "true" : "false"),
                                in: nil, in: .defaultClient, completionHandler: nil)
    }
    var onScrollBoundary: ((CGFloat) -> Void)? {
        get { boundary.handle }
        set { boundary.handle = newValue }
    }
    var onStatusChange: (() -> Void)?
    private(set) var error: String?
    private(set) var documentRevision = 0
    private var hasAdapter = false
    private var settleTimeout: DispatchWorkItem?
    private var presentationNavigation: WKNavigation? {
        didSet {
            settleTimeout?.cancel()
            settleTimeout = nil
        }
    }
    var isPreparing: Bool { presentationNavigation != nil }
    private var lastRequest: URLRequest?
    var mainFrameMethod = "GET"
    private var backObservation: NSKeyValueObservation?
    private let presentationRefresh = PresentationRefresh()
    // Tests replace the web view's document, media probe, and navigation.
    var presentationClient: PresentationClient?
    struct PresentationClient {
        var hasDocument: () -> Bool
        var probe: (@escaping (Bool) -> Void) -> Void
        var reloadFromOrigin: () -> WKNavigation?
        var load: (URLRequest) -> WKNavigation?
        var reload: () -> WKNavigation?
    }

    init(tool: WebTool) {
        homeURL = tool.url
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(boundary, contentWorld: .defaultClient, name: "dashboardScroll")
        configuration.userContentController.addUserScript(WKUserScript(source: ScrollBoundary.script,
            injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.userContentController.addUserScript(
            WKUserScript(source: BrowserLinks.script, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.mediaMonitor, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.scrollbarStyle, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        if let url = tool.url {
            for script in tool.scripts {
                guard let injection = script.injection(for: url) else { continue }
                hasAdapter = true
                configuration.userContentController.addUserScript(
                    WKUserScript(source: injection.source, injectionTime: injection.atStart ? .atDocumentStart : .atDocumentEnd,
                                 forMainFrameOnly: true)
                )
            }
        }
        view = ToolWebView(frame: .zero, configuration: configuration)
        super.init()
        view.underPageBackgroundColor = .clear
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        view.uiDelegate = self
        backObservation = view.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.onStatusChange?() }
        }
    }

    private static let scrollbarStyle = """
    (() => {
        const style = document.createElement('style');
        style.textContent = `
            @media (prefers-contrast: no-preference) {
                :root { scrollbar-width: thin; }
                ::-webkit-scrollbar { width: 5px; height: 5px; }
                ::-webkit-scrollbar-thumb { background: rgba(110, 120, 138, .52); border-radius: 5px; }
                ::-webkit-scrollbar-track, ::-webkit-scrollbar-corner { background: transparent; }
            }
        `;
        (document.head || document.documentElement).prepend(style);
    })();
    """

    private func open(_ url: URL) -> WKNavigation? {
        let request = URLRequest(url: url)
        lastRequest = request
        if let presentationClient { return presentationClient.load(request) }
        return view.load(request)
    }

    func goHome() {
        guard let homeURL else { return }
        presentationRefresh.invalidate()
        presentationNavigation = open(homeURL)
        updateError(nil)
    }

    func reload() {
        presentationRefresh.invalidate()
        if error != nil, let lastRequest {
            presentationNavigation = presentationClient?.load(lastRequest) ?? view.load(lastRequest)
        } else {
            presentationNavigation = presentationClient?.reload() ?? view.reload()
        }
        onStatusChange?()
    }

    func cancelPresentationRefresh() {
        presentationRefresh.invalidate()
    }

    func refreshForPresentation(entryURL: URL) {
        // Reopening a card must not replay an earlier form submission.
        let reusable = error == nil && mainFrameMethod == "GET" && hasPresentationDocument
        let probe = presentationClient?.probe ?? { [weak self] completion in
            self?.probePlayback(completion)
        }
        presentationRefresh.refresh(canReuseDocument: reusable, preparing: isPreparing, probe: probe) { [weak self] action in
            self?.apply(action, entryURL: entryURL)
        }
    }

    private var hasPresentationDocument: Bool {
        presentationClient?.hasDocument() ?? (view.backForwardList.currentItem != nil)
    }

    private func apply(_ action: PresentationRefresh.Action, entryURL: URL) {
        guard !isPreparing else { return }
        let reusable = error == nil && mainFrameMethod == "GET" && hasPresentationDocument
        switch action {
        case .keepLivePage where reusable:
            // Leave the live WKWebView in place. isPreparing stays false, so the card
            // does not cover it with the cached snapshot.
            onStatusChange?()
        case .reloadFromOrigin where reusable:
            let navigation = presentationClient?.reloadFromOrigin() ?? view.reloadFromOrigin()
            beginPresentation(navigation ?? open(entryURL))
        case .loadEntry, .keepLivePage, .reloadFromOrigin:
            beginPresentation(open(entryURL))
        }
    }

    private func beginPresentation(_ navigation: WKNavigation?) {
        presentationNavigation = navigation
        onStatusChange?()
    }

    private func probePlayback(_ completion: @escaping (Bool) -> Void) {
        var webKit: WKMediaPlaybackState?
        var page: Bool?
        var finished = false
        func finish(_ playing: Bool) {
            guard !finished else { return }
            finished = true
            completion(playing)
        }
        func consider() {
            guard let webKit, let page else { return }
            finish(MediaPlayback.isAudible(webKit: webKit, page: page))
        }
        view.requestMediaPlaybackState { state in
            DispatchQueue.main.async {
                webKit = state
                if state == .playing { finish(true) } else { consider() }
            }
        }
        view.evaluateJavaScript(Self.mediaPlayingProbe) { result, _ in
            DispatchQueue.main.async {
                page = Self.playbackFlag(result)
                if page == true { finish(true) } else { consider() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            guard !finished else { return }
            finish(MediaPlayback.isAudible(webKit: webKit ?? .none, page: page ?? false))
        }
    }

    private static func playbackFlag(_ result: Any?) -> Bool {
        if let value = result as? Bool { return value }
        if let value = result as? NSNumber { return value.boolValue }
        return false
    }

    static let mediaMonitor = """
    (() => {
        const elements = [];
        const contexts = [];
        const track = (list, value) => {
            if (!value) return;
            let kept = 0;
            let seen = false;
            for (let i = 0; i < list.length; i++) {
                const current = list[i].deref();
                if (!current || (current === value && seen)) continue;
                if (current === value) seen = true;
                list[kept++] = list[i];
            }
            list.length = kept;
            if (!seen) list.push(new WeakRef(value));
        };
        const nativePlay = globalThis.HTMLMediaElement && HTMLMediaElement.prototype.play;
        if (typeof nativePlay === 'function') {
            HTMLMediaElement.prototype.play = function () {
                track(elements, this);
                return nativePlay.apply(this, arguments);
            };
        }
        const wrap = (name) => {
            const Native = globalThis[name];
            if (typeof Native !== 'function') return;
            function Wrapped() {
                const ctx = Reflect.construct(Native, arguments, new.target);
                track(contexts, ctx);
                return ctx;
            }
            Wrapped.prototype = Native.prototype;
            Object.setPrototypeOf(Wrapped, Native);
            try { Object.defineProperty(Wrapped, 'name', { value: name }); } catch (e) {}
            globalThis[name] = Wrapped;
        };
        wrap('AudioContext');
        wrap('webkitAudioContext');
        const live = (el) => !!el && !el.paused && !el.ended;
        globalThis.__spicydogMediaPlaying = () => {
            const nodes = globalThis.document ? document.querySelectorAll('audio, video') : [];
            for (const el of nodes) if (live(el)) return true;
            for (const ref of elements) if (live(ref.deref())) return true;
            for (const ref of contexts) {
                const ctx = ref.deref();
                if (ctx && ctx.state === 'running') return true;
            }
            return false;
        };
    })();
    """

    static let mediaPlayingProbe = """
    (() => {
        if (typeof globalThis.__spicydogMediaPlaying === 'function') return !!globalThis.__spicydogMediaPlaying();
        if (!globalThis.document) return false;
        for (const el of document.querySelectorAll('audio, video')) {
            if (!el.paused && !el.ended) return true;
        }
        return false;
    })()
    """

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.targetFrame?.isMainFrame == true {
            mainFrameMethod = navigationAction.request.httpMethod?.uppercased() ?? "GET"
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        // A navigation that started while the media check is in flight owns the page.
        if !isPreparing { presentationRefresh.invalidate() }
        if let navigation, isPreparing || hasAdapter {
            presentationNavigation = navigation
        }
        if let url = webView.url { lastRequest = URLRequest(url: url) }
        updateError(nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url { lastRequest = URLRequest(url: url) }
        if dashboardOverflow { syncScrollMode() }
        documentRevision += 1
        guard hasAdapter, let navigation, presentationNavigation === navigation else {
            finishPresentation(navigation)
            updateError(nil)
            return
        }
        // A script can still be rebuilding the card after the main frame finishes.
        let reveal = { [weak self, weak navigation] in
            guard let self, let navigation, self.presentationNavigation === navigation else { return }
            self.finishPresentation(navigation)
            self.updateError(nil)
        }
        let timeout = DispatchWorkItem(block: reveal)
        settleTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: timeout)
        webView.callAsyncJavaScript(Self.waitForCard, arguments: [:], in: nil, in: .defaultClient) { _ in
            reveal()
        }
    }

    static let waitForCard = """
    return await new Promise(resolve => {
        const root = document.documentElement;
        const start = performance.now();
        let quiet, limit, frame, paintLimit, done = false;
        const finish = () => {
            if (done) return;
            done = true;
            observer.disconnect();
            clearTimeout(quiet);
            clearTimeout(limit);
            clearTimeout(paintLimit);
            cancelAnimationFrame(frame);
            resolve(true);
        };
        const painted = () => {
            paintLimit = setTimeout(finish, 150);
            frame = requestAnimationFrame(() => { frame = requestAnimationFrame(finish); });
        };
        const changed = () => {
            clearTimeout(paintLimit);
            clearTimeout(quiet);
            cancelAnimationFrame(frame);
            const state = root.getAttribute('data-spicydog-ready');
            if (state === 'true') {
                observer.disconnect();
                painted();
            } else if (state !== 'false') {
                quiet = setTimeout(painted, Math.max(280, 600 - (performance.now() - start)));
            }
        };
        const observer = new MutationObserver(changed);
        observer.observe(root, { subtree: true, childList: true, characterData: true,
            attributes: true, attributeFilter: ['class','style','hidden','data-spicydog-ready'] });
        limit = setTimeout(finish, 2800);
        changed();
    });
    """

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        report(error, navigation: navigation)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error, navigation: navigation)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        presentationNavigation = nil
        updateError("页面已停止运行，请重新加载。")
    }

    private func finishPresentation(_ navigation: WKNavigation?) {
        if presentationNavigation === navigation { presentationNavigation = nil }
    }

    private func report(_ error: Error, navigation: WKNavigation?) {
        let preparationEnded = presentationNavigation != nil && presentationNavigation === navigation
        finishPresentation(navigation)
        let underlying = error as NSError
        if underlying.domain == NSURLErrorDomain && underlying.code == NSURLErrorCancelled {
            if preparationEnded { onStatusChange?() }
            return
        }
        if let url = underlying.userInfo[NSURLErrorFailingURLErrorKey] as? URL {
            lastRequest = URLRequest(url: url)
        }
        updateError(error.localizedDescription)
    }

    private func updateError(_ message: String?) {
        error = message
        onStatusChange?()
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let request = navigationAction.request
        guard navigationAction.targetFrame == nil, let url = request.url, BrowserLinks.accepts(url) else { return nil }
        if (request.httpMethod ?? "GET").uppercased() == "GET" {
            NSWorkspace.shared.open(url)
        } else {
            // Opening a URL externally would discard submitted form data.
            lastRequest = request
            webView.load(request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        showDialog(message, frame: frame, cancel: false) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        showDialog(message, frame: frame, cancel: true, completion: completionHandler)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let entry = NSTextField(frame: NSRect(x: 0, y: 0, width: 290, height: 24))
        entry.stringValue = defaultText ?? ""
        showDialog(prompt, frame: frame, cancel: true, accessory: entry) { accepted in
            completionHandler(accepted ? entry.stringValue : nil)
        }
    }

    private func showDialog(_ message: String, frame: WKFrameInfo, cancel: Bool,
                            accessory: NSView? = nil, completion: @escaping (Bool) -> Void) {
        guard let window = view.window, window.isVisible, window.attachedSheet == nil,
              view.alphaValue > 0, !view.isHiddenOrHasHiddenAncestor else { completion(false); return }
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? "网页消息" : frame.securityOrigin.host
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        if cancel { alert.addButton(withTitle: "取消") }
        alert.accessoryView = accessory
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn)
        }
    }
}
