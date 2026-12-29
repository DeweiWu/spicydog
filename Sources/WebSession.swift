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
    private var mainFrameMethod = "GET"
    private var backObservation: NSKeyValueObservation?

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
        return view.load(request)
    }

    func goHome() {
        guard let homeURL else { return }
        presentationNavigation = open(homeURL)
        updateError(nil)
    }

    func reload() {
        if error != nil, let lastRequest {
            presentationNavigation = view.load(lastRequest)
        } else {
            presentationNavigation = view.reload()
        }
        onStatusChange?()
    }

    enum PresentationAction {
        case keep, openEntry, reload

        static func decide(firstOpen: Bool, refreshOnOpen: Bool, preparing: Bool,
                           canReload: Bool) -> Self {
            guard !preparing, firstOpen || refreshOnOpen else { return .keep }
            return firstOpen || !canReload ? .openEntry : .reload
        }
    }

    func refreshForPresentation(entryURL: URL, firstOpen: Bool, refreshOnOpen: Bool) {
        // Reopening a card must not replay an earlier form submission.
        let canReload = error == nil && mainFrameMethod == "GET" && view.backForwardList.currentItem != nil
        switch PresentationAction.decide(firstOpen: firstOpen, refreshOnOpen: refreshOnOpen,
                                         preparing: isPreparing || view.isLoading, canReload: canReload) {
        case .keep:
            return
        case .openEntry:
            presentationNavigation = open(entryURL)
        case .reload:
            presentationNavigation = view.reload() ?? open(entryURL)
        }
        onStatusChange?()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.targetFrame?.isMainFrame == true {
            mainFrameMethod = navigationAction.request.httpMethod?.uppercased() ?? "GET"
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let navigation, isPreparing || hasAdapter {
            presentationNavigation = navigation
        }
        if let url = webView.url { lastRequest = URLRequest(url: url) }
        updateError(nil)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let navigation, presentationNavigation === navigation else { return }
        // Reveal the main document independently of images and subframes.
        webView.callAsyncJavaScript(Self.waitForCard, arguments: ["adapter": hasAdapter],
                                    in: nil, in: .defaultClient) { [weak self, weak navigation] result in
            guard case .success = result, let self, let navigation,
                  self.presentationNavigation === navigation else { return }
            self.finishPresentation(navigation)
            self.updateError(nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let url = webView.url { lastRequest = URLRequest(url: url) }
        if dashboardOverflow { syncScrollMode() }
        documentRevision += 1
        if hasAdapter, let navigation, presentationNavigation === navigation {
            // Hidden pages can throttle both JS timers and animation frames.
            let timeout = DispatchWorkItem { [weak self, weak navigation] in
                guard let self, let navigation, self.presentationNavigation === navigation else { return }
                self.finishPresentation(navigation)
                self.updateError(nil)
            }
            settleTimeout = timeout
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: timeout)
        } else {
            finishPresentation(navigation)
            updateError(nil)
        }
    }

    static let waitForCard = """
    if (document.readyState === 'loading') {
        await new Promise(resolve => document.addEventListener('DOMContentLoaded', resolve, {once:true}));
    }
    if (!adapter) return true;
    return await new Promise(resolve => {
        const root = document.documentElement;
        let frame, paintLimit, limit;
        const finish = () => {
            observer.disconnect();
            clearTimeout(limit);
            clearTimeout(paintLimit);
            cancelAnimationFrame(frame);
            resolve(true);
        };
        const changed = () => {
            cancelAnimationFrame(frame);
            clearTimeout(paintLimit);
            if (root.getAttribute('data-spicydog-ready') === 'false') return;
            // During notch hover the panel is still hidden. WebKit may suspend
            // frame callbacks, but document-end scripts have already run.
            if (document.hidden) {
                paintLimit = setTimeout(finish, 0);
                return;
            }
            paintLimit = setTimeout(finish, 34);
            frame = requestAnimationFrame(() => { frame = requestAnimationFrame(finish); });
        };
        const observer = new MutationObserver(changed);
        observer.observe(root, { attributes: true, attributeFilter: ['data-spicydog-ready'] });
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
        updateError(L("页面已停止运行，请重新加载。"))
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? L("网页消息") : frame.securityOrigin.host
        alert.informativeText = message
        alert.addButton(withTitle: L("确定"))
        if cancel { alert.addButton(withTitle: L("取消")) }
        alert.accessoryView = accessory
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn)
        }
    }
}
