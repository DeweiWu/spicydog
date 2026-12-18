import AppKit
import JavaScriptCore
import WebKit

@main
struct WebSessionTests {
    static func main() {
        _ = NSApplication.shared
        let entry = URL(string: "https://asoftmurmur.com/")!
        checkMediaPlayback()
        checkMediaMonitor()
        checkPresentationRefresh()
        checkSessions(entry)
        print("WebSession checks passed")
    }
}

private func checkMediaPlayback() {
    precondition(MediaPlayback.isAudible(webKit: .playing, page: false))
    precondition(MediaPlayback.isAudible(webKit: .playing, page: true))
    // asoftmurmur.com keeps unused <audio> elements paused while others play.
    // WebKit reports that mix as paused; the page probe is what keeps it alive.
    precondition(MediaPlayback.isAudible(webKit: .paused, page: true))
    precondition(MediaPlayback.isAudible(webKit: .suspended, page: true))
    precondition(MediaPlayback.isAudible(webKit: .none, page: true))
    precondition(!MediaPlayback.isAudible(webKit: .paused, page: false))
    precondition(!MediaPlayback.isAudible(webKit: .suspended, page: false))
    precondition(!MediaPlayback.isAudible(webKit: .none, page: false))
}

private func evaluate(_ context: JSContext, _ source: String) -> JSValue? {
    let value = context.evaluateScript(source)
    if let exception = context.exception {
        preconditionFailure(exception.toString())
    }
    return value
}

private func checkMediaMonitor() {
    let context = JSContext()!
    context.exceptionHandler = { _, exception in
        preconditionFailure(exception?.toString() ?? "JavaScript exception")
    }
    _ = evaluate(context, """
    globalThis.HTMLMediaElement = class HTMLMediaElement {}
    HTMLMediaElement.prototype.play = function () { this.played = true; return { catch() {} }; };
    globalThis.elements = [];
    globalThis.document = { querySelectorAll() { return globalThis.elements; } };
    globalThis.AudioContext = class NativeAudioContext { constructor() { this.state = 'suspended'; } };
    globalThis.__created = 0;
    globalThis.__derefs = 0;
    const RealWeakRef = WeakRef;
    function CountingWeakRef(target) {
        const ref = new RealWeakRef(target);
        __created++;
        this.deref = function () {
            __derefs++;
            if (target && target.dead) return undefined;
            return ref.deref();
        };
    }
    globalThis.WeakRef = CountingWeakRef;
    """)
    _ = evaluate(context, WebSession.mediaMonitor)
    _ = evaluate(context, """
    const playing = new HTMLMediaElement();
    playing.paused = false;
    playing.ended = false;
    const quiet = new HTMLMediaElement();
    quiet.paused = true;
    quiet.ended = false;
    elements.push(playing, quiet);
    const mixed = __spicydogMediaPlaying();
    elements.length = 0;
    const detachedBeforePlay = __spicydogMediaPlaying();
    playing.play();
    const detached = __spicydogMediaPlaying();
    playing.paused = true;
    const ctx = new AudioContext();
    ctx.state = 'running';
    const contextOnly = __spicydogMediaPlaying();
    ctx.state = 'suspended';
    const silent = __spicydogMediaPlaying();
    const createdBeforeRepeat = __created;
    for (let i = 0; i < 8; i++) playing.play();
    globalThis.__cases = {
        mixed, detachedBeforePlay, detached, contextOnly, silent,
        createdBeforeRepeat, createdAfterRepeat: __created
    };
    """)
    let cases = context.objectForKeyedSubscript("__cases")!
    func flag(_ key: String) -> Bool { cases.objectForKeyedSubscript(key)?.toBool() ?? false }
    func number(_ key: String) -> Int { Int(cases.objectForKeyedSubscript(key)?.toInt32() ?? -1) }
    precondition(flag("mixed"))
    precondition(!flag("detachedBeforePlay"))
    precondition(flag("detached"))
    precondition(flag("contextOnly"))
    precondition(!flag("silent"))
    precondition(number("createdBeforeRepeat") > 0)
    precondition(number("createdAfterRepeat") == number("createdBeforeRepeat"))
    checkWeakRefPruning()

    let fallback = JSContext()!
    fallback.exceptionHandler = { _, exception in
        preconditionFailure(exception?.toString() ?? "JavaScript exception")
    }
    _ = evaluate(fallback, """
    globalThis.document = { querySelectorAll() { return globalThis.nodes; } };
    globalThis.nodes = [{ paused: false, ended: false }, { paused: true, ended: false }];
    """)
    precondition(evaluate(fallback, WebSession.mediaPlayingProbe)?.toBool() == true)
    _ = evaluate(fallback, "globalThis.nodes = [{ paused: true, ended: false }, { paused: true, ended: true }];")
    precondition(evaluate(fallback, WebSession.mediaPlayingProbe)?.toBool() == false)
}

private func checkWeakRefPruning() {
    let context = JSContext()!
    context.exceptionHandler = { _, exception in
        preconditionFailure(exception?.toString() ?? "JavaScript exception")
    }
    _ = evaluate(context, """
    globalThis.HTMLMediaElement = class HTMLMediaElement {}
    HTMLMediaElement.prototype.play = function () { return { catch() {} }; };
    globalThis.elements = [];
    globalThis.document = { querySelectorAll() { return globalThis.elements; } };
    globalThis.__created = 0;
    globalThis.__derefs = 0;
    const RealWeakRef = WeakRef;
    function CountingWeakRef(target) {
        const ref = new RealWeakRef(target);
        __created++;
        this.deref = function () {
            __derefs++;
            if (target && target.dead) return undefined;
            return ref.deref();
        };
    }
    globalThis.WeakRef = CountingWeakRef;
    """)
    _ = evaluate(context, WebSession.mediaMonitor)
    _ = evaluate(context, """
    const first = new HTMLMediaElement();
    first.paused = false;
    first.ended = false;
    for (let i = 0; i < 8; i++) first.play();
    const afterRepeat = __created;
    first.dead = true;
    const second = new HTMLMediaElement();
    second.paused = false;
    second.ended = false;
    second.play();
    const afterNext = __created;
    __derefs = 0;
    second.play();
    globalThis.__prune = { afterRepeat, afterNext, derefsOnReplay: __derefs, stillPlaying: __spicydogMediaPlaying() };
    """)
    let prune = context.objectForKeyedSubscript("__prune")!
    func number(_ key: String) -> Int { Int(prune.objectForKeyedSubscript(key)?.toInt32() ?? -1) }
    // Eight crossfade play() calls on one element allocate a single ref.
    precondition(number("afterRepeat") == 1)
    // A collected element is dropped before the next track is recorded.
    precondition(number("afterNext") == 2)
    precondition(number("derefsOnReplay") == 1)
    precondition(prune.objectForKeyedSubscript("stillPlaying")?.toBool() == true)
}

private func checkPresentationRefresh() {
    var actions: [PresentationRefresh.Action] = []
    let playing = PresentationRefresh()
    playing.refresh(canReuseDocument: true, preparing: false, probe: { $0(true) }, perform: { actions.append($0) })
    precondition(actions == [.keepLivePage] && !playing.probing)

    actions.removeAll()
    let paused = PresentationRefresh()
    paused.refresh(canReuseDocument: true, preparing: false, probe: { $0(false) }, perform: { actions.append($0) })
    precondition(actions == [.reloadFromOrigin] && !paused.probing)

    actions.removeAll()
    var probed = false
    let unhealthy = PresentationRefresh()
    unhealthy.refresh(canReuseDocument: false, preparing: false, probe: { _ in probed = true }, perform: { actions.append($0) })
    precondition(!probed && actions == [.loadEntry])

    actions.removeAll()
    probed = false
    let busy = PresentationRefresh()
    busy.refresh(canReuseDocument: true, preparing: true, probe: { _ in probed = true }, perform: { actions.append($0) })
    precondition(!probed && actions.isEmpty && !busy.probing)

    var probes = 0
    var completion: ((Bool) -> Void)?
    let inflight = PresentationRefresh()
    inflight.refresh(canReuseDocument: true, preparing: false, probe: { probes += 1; completion = $0 }, perform: { _ in })
    inflight.refresh(canReuseDocument: true, preparing: false, probe: { _ in probes += 1 }, perform: { _ in })
    precondition(probes == 1 && inflight.probing)
    completion?(true)
    precondition(!inflight.probing)

    actions.removeAll()
    completion = nil
    let cancelled = PresentationRefresh()
    cancelled.refresh(canReuseDocument: true, preparing: false, probe: { completion = $0 }, perform: { actions.append($0) })
    cancelled.invalidate()
    completion?(false)
    completion?(true)
    precondition(actions.isEmpty && !cancelled.probing)

    actions.removeAll()
    let once = PresentationRefresh()
    once.refresh(canReuseDocument: true, preparing: false, probe: { completion in
        completion(false)
        completion(false)
    }, perform: { actions.append($0) })
    precondition(actions == [.reloadFromOrigin])
}

private func checkSessions(_ entry: URL) {
    let playing = ScriptedPage()
    playing.hasDocument = true
    playing.immediate = true
    let live = makeSession(playing)
    var states: [(Bool, String?)] = []
    live.onStatusChange = { [weak live] in states.append((live?.isPreparing == true, live?.error)) }
    live.refreshForPresentation(entryURL: entry)
    precondition(states.count == 1 && states[0].0 == false && states[0].1 == nil)
    precondition(!live.isPreparing && live.error == nil && live.documentRevision == 0)
    precondition(playing.originReloads == 0 && playing.loads.isEmpty && playing.reloads == 0)

    let pending = ScriptedPage()
    pending.hasDocument = true
    let waiting = makeSession(pending)
    var updates = 0
    waiting.onStatusChange = { updates += 1 }
    waiting.refreshForPresentation(entryURL: entry)
    precondition(pending.probeCount == 1 && !waiting.isPreparing && waiting.error == nil && updates == 0)
    precondition(pending.originReloads == 0 && pending.loads.isEmpty)
    pending.finish(true)
    precondition(updates == 1 && !waiting.isPreparing && pending.originReloads == 0)

    let silent = ScriptedPage()
    silent.hasDocument = true
    silent.immediate = false
    let refresh = makeSession(silent)
    var sawUpdate = false
    refresh.onStatusChange = { sawUpdate = true }
    refresh.refreshForPresentation(entryURL: entry)
    precondition(silent.probeCount == 1 && silent.originReloads == 1 && silent.loads == [entry])
    precondition(refresh.error == nil && sawUpdate)

    let failed = ScriptedPage()
    failed.hasDocument = true
    failed.immediate = true
    let broken = makeSession(failed)
    broken.webView(broken.view, didFail: nil, withError: URLError(.cannotConnectToHost))
    precondition(broken.error != nil)
    broken.refreshForPresentation(entryURL: entry)
    precondition(failed.probeCount == 0 && failed.originReloads == 0 && failed.loads == [entry])

    let posted = ScriptedPage()
    posted.hasDocument = true
    posted.immediate = true
    let form = makeSession(posted)
    form.mainFrameMethod = "POST"
    form.refreshForPresentation(entryURL: entry)
    precondition(posted.probeCount == 0 && posted.originReloads == 0 && posted.loads == [entry])

    let fresh = ScriptedPage()
    fresh.immediate = true
    let initial = makeSession(fresh)
    initial.refreshForPresentation(entryURL: entry)
    precondition(!fresh.hasDocument && fresh.probeCount == 0 && fresh.originReloads == 0 && fresh.loads == [entry])

    let direct = ScriptedPage()
    direct.hasDocument = true
    direct.failIfProbed = true
    let reloaded = makeSession(direct)
    reloaded.reload()
    precondition(direct.probeCount == 0 && direct.reloads == 1 && direct.originReloads == 0 && direct.loads.isEmpty)

    let racing = ScriptedPage()
    racing.hasDocument = true
    let race = makeSession(racing)
    race.refreshForPresentation(entryURL: entry)
    race.reload()
    racing.finish(false)
    racing.finish(true)
    precondition(racing.reloads == 1 && racing.originReloads == 0 && racing.loads.isEmpty)

    let again = ScriptedPage()
    let recovered = makeSession(again)
    recovered.refreshForPresentation(entryURL: entry)
    recovered.webView(recovered.view, didFail: nil, withError: URLError(.cannotConnectToHost))
    again.loads.removeAll()
    recovered.reload()
    precondition(again.loads == [entry] && again.reloads == 0 && again.originReloads == 0)

    let home = ScriptedPage()
    home.hasDocument = true
    let session = makeSession(home)
    session.refreshForPresentation(entryURL: entry)
    session.goHome()
    home.finish(true)
    precondition(home.loads == [session.homeURL] && home.originReloads == 0 && home.reloads == 0 && session.error == nil)

    let hidden = ScriptedPage()
    hidden.hasDocument = true
    let closed = makeSession(hidden)
    var closedUpdates = 0
    closed.onStatusChange = { closedUpdates += 1 }
    closed.refreshForPresentation(entryURL: entry)
    closed.cancelPresentationRefresh()
    hidden.finish(false)
    precondition(closedUpdates == 0 && !closed.isPreparing && closed.error == nil)
    precondition(hidden.originReloads == 0 && hidden.loads.isEmpty)
    hidden.immediate = false
    closed.refreshForPresentation(entryURL: entry)
    precondition(hidden.originReloads == 1 && hidden.loads == [entry])

    let navigating = ScriptedPage()
    navigating.hasDocument = true
    let moved = makeSession(navigating)
    moved.refreshForPresentation(entryURL: entry)
    moved.webView(moved.view, didStartProvisionalNavigation: nil)
    navigating.finish(false)
    precondition(navigating.originReloads == 0 && navigating.loads.isEmpty && !moved.isPreparing)

    let resumed = ScriptedPage()
    resumed.hasDocument = true
    resumed.immediate = true
    let next = makeSession(resumed)
    next.refreshForPresentation(entryURL: entry)
    precondition(resumed.originReloads == 0)
    resumed.immediate = false
    next.refreshForPresentation(entryURL: entry)
    precondition(resumed.probeCount == 2 && resumed.originReloads == 1 && resumed.loads == [entry])
}

private final class ScriptedPage {
    var hasDocument = false
    var loads: [URL] = []
    var originReloads = 0
    var reloads = 0
    var probeCount = 0
    var pending: ((Bool) -> Void)?
    var immediate: Bool?
    var failIfProbed = false

    func client() -> WebSession.PresentationClient {
        WebSession.PresentationClient(
            hasDocument: { self.hasDocument },
            probe: { completion in
                self.probeCount += 1
                precondition(!self.failIfProbed, "media probe should not run")
                if let immediate = self.immediate {
                    completion(immediate)
                } else {
                    self.pending = completion
                }
            },
            reloadFromOrigin: {
                self.originReloads += 1
                return nil
            },
            load: { request in
                if let url = request.url { self.loads.append(url) }
                return nil
            },
            reload: {
                self.reloads += 1
                return nil
            }
        )
    }

    func finish(_ playing: Bool) {
        let completion = pending
        pending = nil
        completion?(playing)
    }
}

private func makeSession(_ page: ScriptedPage) -> WebSession {
    var tool = WebTool()
    tool.address = "https://asoftmurmur.com/"
    tool.name = "Ambient"
    let session = WebSession(tool: tool)
    session.presentationClient = page.client()
    return session
}
