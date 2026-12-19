import Foundation
import Security
import CryptoKit

@main
struct RepositoryTests {
    static func main() async throws {
        var player = WebTool()
        precondition(player.refreshOnOpen)
        player.refreshOnOpen = false
        let savedPlayer = try JSONEncoder().encode(player)
        let restoredPlayer = try JSONDecoder().decode(WebTool.self, from: savedPlayer)
        precondition(!restoredPlayer.refreshOnOpen)
        var legacyPlayer = try JSONSerialization.jsonObject(with: savedPlayer) as! [String: Any]
        legacyPlayer.removeValue(forKey: "refreshOnOpen")
        let migratedPlayer = try JSONDecoder().decode(WebTool.self, from: JSONSerialization.data(withJSONObject: legacyPlayer))
        precondition(migratedPlayer.refreshOnOpen)

        func response(_ fields: String, status: Int = 200) -> Data {
            Data("HTTP/1.0 \(status) Test\r\n\(fields)\r\n\r\nabc".utf8)
        }
        let valid = response("Content-Length: 3")
        let payload = try PinnedRepository.body(valid, limit: 3)
        precondition(payload == Data("abc".utf8))
        precondition((try? PinnedRepository.body(valid, limit: 2)) == nil)
        for invalid in [response("Content-Length: 3", status: 302), response("Content-Length: 4"),
                        response("Content-Length: 3\r\nContent-Type: text/html"),
                        response("Content-Length: 3\r\nTransfer-Encoding: chunked")] {
            precondition((try? PinnedRepository.body(invalid, limit: 20)) == nil)
        }
        let oldPanel = try JSONDecoder().decode(PanelPreferences.self, from:
            Data(#"{"hoverEnabled":true,"hoverDelay":0.15,"autoHide":true,"hideDelay":0.5}"#.utf8))
        precondition(oldPanel.dimDesktop ?? true)
        precondition(oldPanel.notchMascot ?? true)
        precondition(oldPanel.showMenuBarIcon ?? true)
        for origin in [CGFloat(-1920), 0, 1440] {
            for inset in [CGFloat(28), 32, 38] {
                let notchFrame = CGRect(x: origin + 590, y: 900 - inset, width: 180, height: inset)
                let mascot = MascotLayout(notch: notchFrame)
                precondition(mascot.windowFrame.maxY == notchFrame.maxY && mascot.band.minY == notchFrame.minY)
                precondition(mascot.band.maxX == notchFrame.minX && mascot.band.width <= 48)
                precondition(abs(mascot.band.width - min(72, ceil(inset * 2.1)) * 2 / 3) <= 1)
                precondition(mascot.outline.minX == mascot.band.minX && mascot.outline.maxX == notchFrame.maxX)
                precondition(mascot.outline.height == inset)
                precondition(mascot.windowFrame.contains(mascot.band))
            }
        }
        precondition([0, 7, 12, 99, 100].map(MascotLayout.label) == ["0", "7", "12", "99", "99+"])
        var disabled = oldPanel
        disabled.showMenuBarIcon = false
        disabled.notchMascot = false
        disabled.dimDesktop = false
        let savedPanel = try JSONDecoder().decode(PanelPreferences.self, from: JSONEncoder().encode(disabled))
        precondition(savedPanel.showMenuBarIcon == false)
        precondition(savedPanel.dimDesktop == false && savedPanel.notchMascot == false)
        for width in [CGFloat(480), 800, 1024, 1280, 2048] {
            for height in [CGFloat(420), 720, 790, 920, 1300] {
                for count in 1...32 {
                    let size = ToolCardLayout.panelSize(count: count, available: CGSize(width: width, height: height))
                    let frames = ToolCardLayout.frames(count: count, viewport: size)
                    precondition(size.width <= width && size.height <= height && frames.count == count)
                    for (index, frame) in frames.enumerated() {
                        precondition(frame.minX >= 0 && frame.maxX <= size.width && frame.size == frames[0].size)
                        precondition(!frames.prefix(index).contains { $0.intersects(frame) })
                    }
                    if width >= 1280 {
                        let first = frames.filter { $0.minY == frames[0].minY }
                        precondition(first.count == ((5...6).contains(count) ? 3 : min(count, 4)))
                    }
                }
            }
        }
        let dashboardSize = ToolCardLayout.panelSize(count: 7, available: CGSize(width: 1440, height: 850))
        let dashboardCards = ToolCardLayout.frames(count: 7, viewport: dashboardSize)
        precondition(dashboardCards[1].minX - dashboardCards[0].maxX == 30)
        precondition(dashboardCards[4].minY - dashboardCards[0].maxY == 30)
        precondition(dashboardCards[0].height - ToolCardLayout.accentDepth == 362)
        precondition(dashboardCards[6].maxY + ToolCardLayout.gap <= dashboardSize.height)
        var colors = Configuration()
        let legacyTools = try JSONSerialization.jsonObject(with: JSONEncoder().encode([WebTool(), WebTool()]))
        let legacyColors = try JSONDecoder().decode(Configuration.self, from: JSONSerialization.data(withJSONObject: ["tools": legacyTools]))
        precondition(legacyColors.tools.map(\.accent) == [.peach, .mint])
        for _ in CardAccent.allCases { colors.tools.append(WebTool()) }
        precondition(Set(colors.tools.compactMap(\.accent)).count == CardAccent.allCases.count)
        colors.tools[0].accent = .rose
        colors.tools.reverse()
        let restoredColors = try JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(colors))
        precondition(restoredColors.tools.last?.accent == .rose)
        for address in ["https://example.org/a?q=1#b", "http://localhost:8080/"] {
            precondition(BrowserLinks.accepts(URL(string: address)!))
        }
        for address in ["file:///tmp/a", "javascript:alert(1)", "https://user:pass@example.org", "https:/missing", "/relative"] {
            precondition(!BrowserLinks.accepts(URL(string: address)!))
        }
        let template = UserScript.cardTemplate.source
        let guide = ScriptGenerationGuide.shared
        let prompt = guide.prompt
        for section in [guide.content, guide.scenarios, guide.theme, guide.colors, guide.glass, guide.links, guide.checks, template] {
            precondition(prompt.components(separatedBy: section).count == 2)
        }
        precondition(guide.links.contains("首选 SpicyDog.openInBrowser(url)") &&
                     guide.links.contains("必须适配跳转后的页面") && guide.links.contains("恢复筛选和滚动位置"))
        precondition(template.contains("color-scheme: light") && !template.contains("prefers-color-scheme"))
        let sample = Plugin("tasks.user.js", template)!
        precondition(sample.install("demo", subscribed: false).address == "https://example.com/tasks")
        precondition(!sample.metadata.matches.isEmpty && sample.version == "1.0.0")
        let missingURL = template.components(separatedBy: "\n").filter { !$0.contains("@url") }.joined(separator: "\n")
        precondition(Plugin("tasks.user.js", missingURL) == nil)
        precondition(Plugin("tasks.user.js", template.replacingOccurrences(of: "https://example.com/tasks", with: "https://example.com/*")) == nil)
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [Fixture.self]
        let base = "https://raw.githubusercontent.com/owner/repo/main/"
        let github = "https://github.com/owner/repo/"
        for path in ["blob/main", "raw/refs/heads/main", "raw/main"] {
            let script = try await Catalog.resolve(github + path + "/plugins/Demo.user.js", configuration: session)
            precondition(script.plugins.first?.name == "Example")
        }
        let lab = "https://gitlab.com/group/team/project/-/"
        precondition(RepositoryURL.normalized(lab + "blob/main/index.json") == lab + "raw/main/index.json")
        let redirected = try await Catalog.resolve(base + "start.user.js", configuration: session)
        precondition(redirected.plugins.first?.name == "Example")
        for path in ["loop.user.js", "html.user.js", "missing.user.js"] {
            let blocked = try? await Catalog.resolve(base + path, configuration: session)
            precondition(blocked == nil)
        }
        let origin = URL(string: base)!
        for address in ["http://example.org", "https://127.0.0.1", "https://[::1]", "https://10.1.1.1", "https://[::ffff:192.168.0.2]", "https://user@example.org"] {
            do {
                try await RepositoryURL.check(from: origin, to: URL(string: address)!, hops: 0, approve: { _,_ in true })
                fatalError(address)
            } catch is Catalog.Failure {}
        }
        let otherPort = URL(string: "https://raw.githubusercontent.com:444/")!
        do {
            try await RepositoryURL.check(from: origin, to: otherPort, hops: 0, approve: nil)
            fatalError("background redirect")
        } catch is Catalog.Failure {}
        try await RepositoryURL.check(from: origin, to: otherPort, hops: 0, approve: { _,_ in true })
        print("URL and redirect checks passed")
        if let dir = ProcessInfo.processInfo.environment["SPICYDOG_TEST_CERTS"] {
            let endpoint = UUID().uuidString + ".invalid:8082"
            func check(_ file: String, _ expected: URLSession.AuthChallengeDisposition) throws -> RepositoryTrust? {
                let data = try Data(contentsOf: URL(fileURLWithPath: dir + "/" + file))
                let cert = SecCertificateCreateWithData(nil, data as CFData)!
                var trust: SecTrust?
                let status = SecTrustCreateWithCertificates(cert, SecPolicyCreateSSL(true, "localhost" as CFString), &trust)
                precondition(status == errSecSuccess)
                SecTrustSetNetworkFetchAllowed(trust!, false)
                let delegate = NoRedirect()
                delegate.evaluate(trust!, endpoint: endpoint) { action, _ in precondition(action == expected) }
                return delegate.pending
            }
            let first = try check("one", .cancelAuthenticationChallenge)!
            let defaults = UserDefaults.standard
            defer { defaults.removeObject(forKey: first.key) }
            precondition(first.previous == nil && defaults.string(forKey: first.key) == nil)
            first.remember()
            _ = try check("one", .useCredential)
            let changed = try check("two", .cancelAuthenticationChallenge)!
            precondition(changed.previous == first.digest && changed.digest != first.digest)
            precondition(defaults.string(forKey: first.key) == first.digest)
            changed.remember()
            _ = try check("two", .useCredential)
            print("TLS trust checks passed")
        }
        for location in ["https://github.com/owner/repo", "https://example.org/store", "https://example.org/store/"] {
            let listing = try await Catalog.resolve(location, configuration: session)
            precondition(listing.plugins.count == 1 && listing.plugins[0].deferred)
            let fetched = try await listing.materialize(listing.plugins[0], configuration: session)
            precondition(fetched.id == "plugins/Demo.user.js" && !fetched.source.isEmpty)
        }
        let index = try await Catalog.resolve(base + "index.json", configuration: session)
        let direct = try await Catalog.resolve(base + "plugins/Demo.user.js", configuration: session)
        precondition(index.title == "Demo" && index.plugins.count == 1)
        precondition(index.plugins.first?.source == direct.plugins.first?.source && direct.plugins.first?.metadata.author == "Demo")
        for path in ["../x.user.js", "https://example.org/x.user.js", "/plugins/X.user.js"] {
            let invalid = Data(#"{"name":"Demo","version":1,"plugins":[{"script":"\#(path)"}]}"#.utf8)
            precondition((try? Catalog.Index.parse(invalid)) == nil)
        }
        var subscriptions = Configuration()
        subscriptions.tools = [direct.plugins[0].install(direct.repository, subscribed: true)]
        subscriptions.repository = index.repository
        let updated = Plugin(direct.plugins[0].id, direct.plugins[0].source.replacingOccurrences(of: "1.0.0", with: "1.1.0"))!
        Catalog(repository: direct.repository, plugins: [updated]).apply(to: &subscriptions)
        precondition(subscriptions.tools[0].origin?.version == "1.1.0" && subscriptions.repository == index.repository)

        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let repo = "https://example.com/team/demo.git"
        for address in [repo, "git@example.com:team/demo.git", "ssh://git@example.com:22/team/demo.git", "https://example.com/group/team/demo/"] {
            precondition(Catalog.displayName(address) == "team/demo")
        }
        let catalog = try Catalog.read(repo, root)
        precondition(catalog.plugins.count == 1 && catalog.skipped == 1)
        let latest = catalog.plugins[0]
        let described = UserScriptMetadata("// ==UserScript==\n// @description Example\n// ==/UserScript==")
        precondition(described.summary == "Example")
        let legacy = try JSONDecoder().decode(Configuration.self, from: Data(#"{"panel":{"hoverEnabled":true,"autoHide":false,"hoverDelay":0.39,"hideDelay":0.92}}"#.utf8))
        precondition(legacy.panel.hoverDelay == 0.39 && legacy.panel.hideDelay == 0.92)
        let old = Plugin(latest.id, latest.source.replacingOccurrences(of: "1.10", with: "1.9"))!
        var config = try JSONDecoder().decode(Configuration.self, from: Data(#"{"tools":[]}"#.utf8))
        var multi = try JSONDecoder().decode(Configuration.self, from: Data(#"{"repository":"https://example.com/team/demo.git"}"#.utf8))
        let other = "https://example.org/plugins/index.json"
        precondition(multi.repositories == [repo] && multi.trackedSources.contains(repo))
        let newer = Catalog(repository: other, plugins: [latest])
        multi.subscribe(Catalog(repository: other, plugins: []))
        multi.record(newer)
        multi.record(newer)
        precondition(multi.pluginBadge == 1 && multi.snapshots[other]?.unread == [latest.id])
        multi.record(catalog)
        precondition(multi.snapshots[repo]?.unread.isEmpty == true)
        multi.tools = [old.install(repo, subscribed: false), old.install(other, subscribed: true)]
        multi.record(newer)
        precondition(multi.pluginBadge == 2 && multi.updateCount(repo) == 1)
        catalog.apply(to: &multi)
        newer.apply(to: &multi)
        precondition(multi.tools[0].origin?.version == old.version && multi.tools[1].origin?.version == latest.version)
        precondition(multi.pluginBadge == 1)
        multi.unsubscribe(repo)
        precondition(multi.pluginBadge == 0 && multi.tools.count == 2 && multi.trackedSources == [other])
        multi.subscribe(catalog)
        precondition(multi.pluginBadge == 1 && multi.repositories.count == 2)
        let restored = try JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(multi))
        precondition(restored == multi)
        precondition(Catalog.sourceKey("https://example.org/plugins/") == Catalog.sourceKey(other))
        print("Multiple repository checks passed")
        let card = old.install(repo, subscribed: true)
        var edited = card
        edited.scripts[0].source += "\n// custom"
        var changed = card
        changed.address += "other"
        config.tools = [card, edited, changed, old.install(repo, subscribed: false), old.install("other", subscribed: true)]
        var manual = WebTool()
        manual.applyScript(UserScript(source: latest.source))
        precondition(manual.name == latest.name && manual.address == latest.address)
        manual.name = "Custom"; manual.address = "https://example.com/custom"
        manual.applyScript(UserScript(source: latest.source))
        precondition(manual.name == "Custom" && manual.address == "https://example.com/custom")
        var renamed = card; renamed.name = "Local name"
        precondition(latest.install(repo, subscribed: true, over: renamed).name == renamed.name)
        let before = config.tools
        catalog.apply(to: &config)
        precondition(config.tools[0].id == card.id && config.tools[0].scripts[0].source == latest.source)
        precondition(config.tools.dropFirst() == before.dropFirst())
        precondition(!old.canUpdate(config.tools[0]))
        let broader = Plugin(latest.id, latest.source.replacingOccurrences(of: "tasks*", with: "*"))!
        precondition(!broader.canUpdate(card))
        let saved = try JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(config))
        precondition(saved.tools == config.tools)
        for bad in ["file:///tmp/x", "https://user:pass@example.com/r", "ext::bad"] {
            if (try? Catalog.fetch(bad)) != nil { fatalError() }
        }
        let storageKey = "webToolConfiguration"
        let backupKey = "webToolConfigurationBackup"
        func configurationDefaults() -> (UserDefaults, String) {
            let name = "SpicyDog.Configuration." + UUID().uuidString
            let defaults = UserDefaults(suiteName: name)!
            defaults.removePersistentDomain(forName: name)
            return (defaults, name)
        }
        let (brokenDefaults, brokenSuite) = configurationDefaults()
        defer { brokenDefaults.removePersistentDomain(forName: brokenSuite) }
        let corrupt = Data(#"{"tools":"nope"}"#.utf8)
        brokenDefaults.set(corrupt, forKey: storageKey)
        let broken = ConfigurationStore(defaults: brokenDefaults)
        precondition(broken.loadWarning != nil && broken.value == Configuration())
        precondition(brokenDefaults.data(forKey: storageKey) == corrupt)
        precondition(brokenDefaults.data(forKey: backupKey) == corrupt)
        var wiped = Configuration()
        wiped.repository = repo
        wiped.tools = [WebTool()]
        broken.update(wiped)
        precondition(broken.value == Configuration())
        precondition(brokenDefaults.data(forKey: storageKey) == corrupt)
        precondition(brokenDefaults.data(forKey: backupKey) == corrupt)
        let olderBackup = Data("older-backup".utf8)
        let different = Data("not-json".utf8)
        brokenDefaults.set(olderBackup, forKey: backupKey)
        brokenDefaults.set(different, forKey: storageKey)
        let again = ConfigurationStore(defaults: brokenDefaults)
        precondition(again.loadWarning != nil)
        precondition(brokenDefaults.data(forKey: backupKey) == olderBackup)
        precondition(brokenDefaults.data(forKey: storageKey) == different)
        again.update(wiped)
        precondition(again.value == Configuration())
        precondition(brokenDefaults.data(forKey: storageKey) == different)
        precondition(brokenDefaults.data(forKey: backupKey) == olderBackup)
        let (legacyDefaults, legacySuite) = configurationDefaults()
        defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
        let legacyDocument = Data(#"{"repository":"https://example.com/team/demo.git","tools":[{"id":"00000000-0000-0000-0000-000000000001","name":"Tasks","address":"https://example.com/tasks","enabled":true,"javascript":"console.log(1)","scriptsEnabled":true}],"panel":{"hoverEnabled":true,"hoverDelay":0.15,"autoHide":true,"hideDelay":0.5}}"#.utf8)
        legacyDefaults.set(legacyDocument, forKey: storageKey)
        let legacyStore = ConfigurationStore(defaults: legacyDefaults)
        precondition(legacyStore.loadWarning == nil && legacyDefaults.data(forKey: backupKey) == nil)
        precondition(legacyStore.value.repositories == [repo] && legacyStore.value.panel.hoverDelay == 0.15)
        precondition(legacyStore.value.tools.count == 1 && legacyStore.value.tools[0].name == "Tasks")
        precondition(legacyStore.value.tools[0].address == "https://example.com/tasks")
        precondition(legacyStore.value.tools[0].scripts.count == 1)
        var revised = legacyStore.value
        revised.panel.hideDelay = 0.33
        legacyStore.update(revised)
        let reloaded = ConfigurationStore(defaults: legacyDefaults)
        precondition(reloaded.loadWarning == nil && reloaded.value.panel.hideDelay == 0.33)
        precondition(reloaded.value.tools[0].scripts.count == 1 && legacyDefaults.data(forKey: backupKey) == nil)
        let (blankDefaults, blankSuite) = configurationDefaults()
        defer { blankDefaults.removePersistentDomain(forName: blankSuite) }
        blankDefaults.set(Data("{}".utf8), forKey: storageKey)
        let blank = ConfigurationStore(defaults: blankDefaults)
        precondition(blank.loadWarning == nil && blank.value.tools.isEmpty)
        blank.update(wiped)
        precondition(blankDefaults.data(forKey: backupKey) == nil)
        precondition(ConfigurationStore(defaults: blankDefaults).value.repository == repo)
        let (emptyDefaults, emptySuite) = configurationDefaults()
        defer { emptyDefaults.removePersistentDomain(forName: emptySuite) }
        let fresh = ConfigurationStore(defaults: emptyDefaults)
        precondition(fresh.loadWarning == nil && fresh.value == Configuration())
        fresh.update(wiped)
        let stored = ConfigurationStore(defaults: emptyDefaults)
        precondition(stored.loadWarning == nil && stored.value.repository == repo && stored.value.tools.count == 1)
        precondition(emptyDefaults.data(forKey: backupKey) == nil)
        print("Configuration persistence checks passed")
        print("Repository checks passed")
    }
}

final class Fixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let value: String
        switch url.path {
        case "/owner/repo/main/start.user.js", "/owner/repo/main/loop.user.js", "/owner/repo/main/missing.user.js":
            let location = url.lastPathComponent == "loop.user.js" ? "loop.user.js" : "plugins/Demo.user.js"
            let status = url.lastPathComponent == "missing.user.js" ? 404 : 302
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Location":location])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        case "/owner/repo/main/html.user.js": value = "<!DOCTYPE html><title>Login</title>"
        case "/repos/owner/repo":
            value = #"{"default_branch":"stable"}"#
        case "/owner/repo/stable/index.json", "/store/index.json":
            value = #"{"version":1,"name":"Demo","plugins":[{"script":"plugins/Demo.user.js","name":"Example","version":"1.0.0","url":"https://example.org/"}]}"#
        case "/owner/repo/main/index.json":
            value = #"{"version":1,"name":"Demo","plugins":[{"script":"plugins/Demo.user.js"}]}"#
        case "/owner/repo/refs/heads/main/plugins/Demo.user.js", "/owner/repo/main/plugins/Demo.user.js", "/owner/repo/stable/plugins/Demo.user.js", "/store/plugins/Demo.user.js":
            value = """
            // ==UserScript==
            // @name Example
            // @version 1.0.0
            // @author Demo
            // @url https://example.org/
            // @match https://example.org/*
            // ==/UserScript==
            console.log(1)
            """
        default: fatalError(url.path)
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(value.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
