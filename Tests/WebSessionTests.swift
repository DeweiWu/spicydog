import AppKit
import JavaScriptCore
import WebKit
import XCTest
@testable import SpicyDog

final class MediaPlaybackTests: XCTestCase {
    func testAudibleWhenWebKitOrThePageIsPlaying() {
        XCTAssertTrue(MediaPlayback.isAudible(webKit: .playing, page: false))
        XCTAssertTrue(MediaPlayback.isAudible(webKit: .playing, page: true))
        // asoftmurmur.com keeps unused <audio> elements paused while others play.
        // WebKit reports that mix as paused; the page probe is what keeps it alive.
        XCTAssertTrue(MediaPlayback.isAudible(webKit: .paused, page: true))
        XCTAssertTrue(MediaPlayback.isAudible(webKit: .suspended, page: true))
        XCTAssertTrue(MediaPlayback.isAudible(webKit: .none, page: true))
        XCTAssertFalse(MediaPlayback.isAudible(webKit: .paused, page: false))
        XCTAssertFalse(MediaPlayback.isAudible(webKit: .suspended, page: false))
        XCTAssertFalse(MediaPlayback.isAudible(webKit: .none, page: false))
    }
}

final class MediaMonitorTests: XCTestCase {
    func testMonitorSeesDomMediaAndRunningAudioContext() {
        let context = JSContext()!
        var failure: String?
        context.exceptionHandler = { _, exception in failure = exception?.toString() }
        context.evaluateScript("""
        globalThis.HTMLMediaElement = class HTMLMediaElement {}
        HTMLMediaElement.prototype.play = function () { this.played = true; return { catch() {} }; };
        globalThis.elements = [];
        globalThis.document = { querySelectorAll() { return globalThis.elements; } };
        globalThis.AudioContext = class NativeAudioContext { constructor() { this.state = 'suspended'; } };
        """)
        context.evaluateScript(WebSession.mediaMonitor)
        context.evaluateScript("""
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
        globalThis.__cases = { mixed, detachedBeforePlay, detached, contextOnly, silent };
        """)
        XCTAssertNil(failure)
        let cases = context.objectForKeyedSubscript("__cases")!
        XCTAssertEqual(cases.objectForKeyedSubscript("mixed")?.toBool(), true)
        XCTAssertEqual(cases.objectForKeyedSubscript("detachedBeforePlay")?.toBool(), false)
        XCTAssertEqual(cases.objectForKeyedSubscript("detached")?.toBool(), true)
        XCTAssertEqual(cases.objectForKeyedSubscript("contextOnly")?.toBool(), true)
        XCTAssertEqual(cases.objectForKeyedSubscript("silent")?.toBool(), false)
    }

    func testProbeFallsBackToDomMediaWithoutTheMonitor() {
        let context = JSContext()!
        var failure: String?
        context.exceptionHandler = { _, exception in failure = exception?.toString() }
        context.evaluateScript("""
        globalThis.document = { querySelectorAll() { return globalThis.nodes; } };
        globalThis.nodes = [{ paused: false, ended: false }, { paused: true, ended: false }];
        """)
        let playing = context.evaluateScript(WebSession.mediaPlayingProbe)
        context.evaluateScript("globalThis.nodes = [{ paused: true, ended: false }, { paused: true, ended: true }];")
        let quiet = context.evaluateScript(WebSession.mediaPlayingProbe)
        XCTAssertNil(failure)
        XCTAssertEqual(playing?.toBool(), true)
        XCTAssertEqual(quiet?.toBool(), false)
    }
}

final class PresentationRefreshTests: XCTestCase {
    func testPlayingKeepsTheLivePage() {
        let refresh = PresentationRefresh()
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { $0(true) }, perform: { actions.append($0) })
        XCTAssertEqual(actions, [.keepLivePage])
        XCTAssertFalse(refresh.probing)
    }

    func testPausedOrSilentMediaReloads() {
        let refresh = PresentationRefresh()
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { $0(false) }, perform: { actions.append($0) })
        XCTAssertEqual(actions, [.reloadFromOrigin])
        XCTAssertFalse(refresh.probing)
    }

    func testUnhealthyDocumentLoadsEntryWithoutProbing() {
        let refresh = PresentationRefresh()
        var probed = false
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: false, preparing: false, probe: { _ in probed = true }, perform: { actions.append($0) })
        XCTAssertFalse(probed)
        XCTAssertEqual(actions, [.loadEntry])
    }

    func testPreparingSkipsTheProbe() {
        let refresh = PresentationRefresh()
        var probed = false
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: true, preparing: true, probe: { _ in probed = true }, perform: { actions.append($0) })
        XCTAssertFalse(probed)
        XCTAssertTrue(actions.isEmpty)
        XCTAssertFalse(refresh.probing)
    }

    func testSecondRefreshWaitsForTheProbeInFlight() {
        let refresh = PresentationRefresh()
        var probes = 0
        var completion: ((Bool) -> Void)?
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { probes += 1; completion = $0 }, perform: { _ in })
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { _ in probes += 1 }, perform: { _ in })
        XCTAssertEqual(probes, 1)
        XCTAssertTrue(refresh.probing)
        completion?(true)
        XCTAssertFalse(refresh.probing)
    }

    func testInvalidateDropsTheInFlightResult() {
        let refresh = PresentationRefresh()
        var completion: ((Bool) -> Void)?
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { completion = $0 }, perform: { actions.append($0) })
        refresh.invalidate()
        completion?(false)
        completion?(true)
        XCTAssertTrue(actions.isEmpty)
        XCTAssertFalse(refresh.probing)
    }

    func testProbeCompletionIsAppliedOnce() {
        let refresh = PresentationRefresh()
        var actions: [PresentationRefresh.Action] = []
        refresh.refresh(canReuseDocument: true, preparing: false, probe: { completion in
            completion(false)
            completion(false)
        }, perform: { actions.append($0) })
        XCTAssertEqual(actions, [.reloadFromOrigin])
    }
}

final class WebSessionPresentationTests: XCTestCase {
    private let entry = URL(string: "https://asoftmurmur.com/")!

    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testSkipsRefreshWhileMediaIsPlayingAndLeavesPresentationIdle() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.immediate = true
        let session = makeSession(page)
        var states: [(Bool, String?)] = []
        session.onStatusChange = { [weak session] in
            states.append((session?.isPreparing == true, session?.error))
        }
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(states.count, 1)
        XCTAssertEqual(states.first?.0, false)
        XCTAssertNil(states.first?.1)
        XCTAssertFalse(session.isPreparing)
        XCTAssertNil(session.error)
        XCTAssertEqual(session.documentRevision, 0)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
        XCTAssertEqual(page.reloads, 0)
    }

    func testInFlightCheckDoesNotCoverTheLivePage() {
        let page = ScriptedPage()
        page.hasDocument = true
        let session = makeSession(page)
        var updates = 0
        session.onStatusChange = { updates += 1 }
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.probeCount, 1)
        XCTAssertFalse(session.isPreparing)
        XCTAssertNil(session.error)
        XCTAssertEqual(updates, 0)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
        page.finish(true)
        XCTAssertEqual(updates, 1)
        XCTAssertFalse(session.isPreparing)
        XCTAssertEqual(page.originReloads, 0)
    }

    func testPausedOrSilentMediaStillRefreshes() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.immediate = false
        let session = makeSession(page)
        var preparingDuringUpdate: Bool?
        session.onStatusChange = { [weak session] in preparingDuringUpdate = session?.isPreparing }
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.probeCount, 1)
        XCTAssertEqual(page.originReloads, 1)
        XCTAssertEqual(page.loads, [entry])
        XCTAssertNil(session.error)
        XCTAssertNotNil(preparingDuringUpdate)
    }

    func testFailedCardLoadsEntryInsteadOfReloading() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.immediate = true
        let session = makeSession(page)
        session.webView(session.view, didFail: nil, withError: URLError(.cannotConnectToHost))
        XCTAssertNotNil(session.error)
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.probeCount, 0)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertEqual(page.loads, [entry])
    }

    func testNonGetDocumentLoadsEntry() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.immediate = true
        let session = makeSession(page)
        session.mainFrameMethod = "POST"
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.probeCount, 0)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertEqual(page.loads, [entry])
    }

    func testInitialLoadDoesNotProbeMedia() {
        let page = ScriptedPage()
        page.immediate = true
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        XCTAssertFalse(page.hasDocument)
        XCTAssertEqual(page.probeCount, 0)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertEqual(page.loads, [entry])
    }

    func testExplicitReloadIgnoresPlayingMedia() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.failIfProbed = true
        let session = makeSession(page)
        session.reload()
        XCTAssertEqual(page.probeCount, 0)
        XCTAssertEqual(page.reloads, 1)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
    }

    func testExplicitReloadWinsOverAnInFlightMediaCheck() {
        let page = ScriptedPage()
        page.hasDocument = true
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        session.reload()
        page.finish(false)
        page.finish(true)
        XCTAssertEqual(page.reloads, 1)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
    }

    func testReloadAfterFailureLoadsTheLastRequest() {
        let page = ScriptedPage()
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        session.webView(session.view, didFail: nil, withError: URLError(.cannotConnectToHost))
        page.loads.removeAll()
        session.reload()
        XCTAssertEqual(page.loads, [entry])
        XCTAssertEqual(page.reloads, 0)
        XCTAssertEqual(page.originReloads, 0)
    }

    func testGoHomeNavigatesWhileMediaWouldKeepPlaying() {
        let page = ScriptedPage()
        page.hasDocument = true
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        session.goHome()
        page.finish(true)
        XCTAssertEqual(page.loads, [session.homeURL])
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertEqual(page.reloads, 0)
        XCTAssertNil(session.error)
    }

    func testClosingThePanelDropsAnInFlightRefresh() {
        let page = ScriptedPage()
        page.hasDocument = true
        let session = makeSession(page)
        var updates = 0
        session.onStatusChange = { updates += 1 }
        session.refreshForPresentation(entryURL: entry)
        session.cancelPresentationRefresh()
        page.finish(false)
        XCTAssertEqual(updates, 0)
        XCTAssertFalse(session.isPreparing)
        XCTAssertNil(session.error)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
        page.immediate = false
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.originReloads, 1)
        XCTAssertEqual(page.loads, [entry])
    }

    func testNavigationDuringTheCheckIsNotFollowedByReload() {
        let page = ScriptedPage()
        page.hasDocument = true
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        session.webView(session.view, didStartProvisionalNavigation: nil)
        page.finish(false)
        XCTAssertEqual(page.originReloads, 0)
        XCTAssertTrue(page.loads.isEmpty)
        XCTAssertFalse(session.isPreparing)
    }

    func testSkipDoesNotStickTheNextPresentation() {
        let page = ScriptedPage()
        page.hasDocument = true
        page.immediate = true
        let session = makeSession(page)
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.originReloads, 0)
        page.immediate = false
        session.refreshForPresentation(entryURL: entry)
        XCTAssertEqual(page.probeCount, 2)
        XCTAssertEqual(page.originReloads, 1)
        XCTAssertEqual(page.loads, [entry])
    }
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
                if self.failIfProbed { XCTFail("media probe should not run") }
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
