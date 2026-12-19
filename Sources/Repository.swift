import Foundation
import CryptoKit
import Security
import JavaScriptCore

struct PluginOrigin: Codable, Equatable {
    let repository, file, version, digest, address: String
    var subscribed: Bool
}

struct Plugin: Identifiable {
    let id, source, name, address, version: String
    let metadata: UserScriptMetadata

    var deferred: Bool { source.isEmpty }
    init?(item: Catalog.Index.Item) {
        guard let title = item.name, !title.isEmpty, let v = item.version,
              v.range(of: #"^[0-9]{1,8}(\.[0-9]{1,8}){0,3}\z"#, options: .regularExpression) != nil,
              let entry = item.url, let u = URL(string: entry), u.host != nil,
              ["https","http"].contains(u.scheme), !entry.contains("*") else { return nil }
        id = item.script; source = ""; name = title; address = entry; version = v
        var meta = UserScriptMetadata("")
        meta.summary = item.description; meta.author = item.author
        metadata = meta
    }

    init?(_ file: String, _ source: String) {
        let meta = UserScriptMetadata(source)
        guard meta.error == nil, let name = meta.name, let address = meta.entry,
              let version = meta.version, version.range(of: #"^[0-9]{1,8}(\.[0-9]{1,8}){0,3}$"#, options: .regularExpression) != nil,
              !meta.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let context = JSGlobalContextCreate(nil) else { return nil }
        defer { JSGlobalContextRelease(context) }
        let code = JSStringCreateWithUTF8CString("(function(GM_addStyle){\n" + meta.code + "\n})")
        defer { JSStringRelease(code) }
        guard !source.utf8.contains(0), JSCheckScriptSyntax(context, code, nil, 1, nil) else { return nil }
        id = file
        self.source = source
        self.name = name
        self.address = address
        self.version = version
        metadata = meta
    }

    static func hash(_ source: String) -> String {
        Data(SHA256.hash(data: Data(source.utf8))).base64EncodedString()
    }

    func install(_ repo: String, subscribed: Bool, over old: WebTool = WebTool()) -> WebTool {
        precondition(!deferred)
        var tool = old
        if old.origin == nil || old.name == old.scripts.first?.name { tool.name = name }
        tool.address = address
        tool.scripts = [UserScript(enabled: old.scripts.first?.enabled ?? true, source: source)]
        tool.origin = PluginOrigin(repository: repo, file: id, version: version,
                                   digest: Self.hash(source), address: address, subscribed: subscribed)
        return tool
    }

    func canUpdate(_ tool: WebTool) -> Bool {
        guard !deferred, let origin = tool.origin, origin.file == id,
              version.compare(origin.version, options: .numeric) == .orderedDescending,
              tool.address == origin.address, tool.address == address, tool.scripts.count == 1,
              Self.hash(tool.scripts[0].source) == origin.digest else { return false }
        let prior = UserScriptMetadata(tool.scripts[0].source)
        return prior.matches == metadata.matches && prior.exclusions == metadata.exclusions &&
            prior.path == metadata.path && prior.timing == metadata.timing
    }
}

struct Catalog {
    let repository: String
    var plugins = [Plugin]()
    var skipped = 0
    var title: String?
    var indexData: Data?
    var indexURL: URL?

    func materialize(_ plugin: Plugin, configuration: URLSessionConfiguration = .ephemeral, approve: RepositoryURL.Approval? = nil) async throws -> Plugin {
        guard plugin.deferred else { return plugin }
        guard let base = indexURL else { throw Failure(message: L("请刷新仓库。")) }
        let target = base.deletingLastPathComponent().appendingPathComponent(plugin.id)
        let data = try await Self.resolve(target.absoluteString, configuration: configuration, approve: approve)
        guard let fetched = data.plugins.first, fetched.version == plugin.version,
              fetched.name == plugin.name, fetched.address == plugin.address,
              let full = Plugin(plugin.id, fetched.source) else {
            throw Failure(message: L("脚本与索引信息不一致，请刷新仓库后重试。"))
        }
        return full
    }

    mutating func prepareUpdates(_ tools: [WebTool]) async throws {
        var bytes = plugins.reduce(0) { $0 + $1.source.utf8.count }
        for i in plugins.indices where plugins[i].deferred {
            let item = plugins[i]
            guard tools.contains(where: { tool in
                guard let link = tool.origin else { return false }
                return link.repository == repository && link.file == item.id && link.subscribed &&
                    item.version.compare(link.version, options: .numeric) == .orderedDescending
            }) else { continue }
            // Leave failed downloads pending without blocking other updates.
            guard let full = try? await materialize(item) else { continue }
            bytes += full.source.utf8.count
            guard bytes <= 8388608 else { throw Failure(message: L("更新超过大小限制。")) }
            plugins[i] = full
        }
    }

    func apply(to config: inout Configuration) {
        var changed = 0, pending = 0
        for i in config.tools.indices {
            let tool = config.tools[i]
            guard let link = tool.origin, link.repository == repository, link.subscribed else { continue }
            guard let plugin = plugins.first(where: { $0.id == link.file }) else { pending += 1; continue }
            if plugin.version == link.version && (plugin.deferred || Plugin.hash(plugin.source) == link.digest) { continue }
            guard plugin.canUpdate(tool) else { pending += 1; continue }
            config.tools[i] = plugin.install(repository, subscribed: true, over: tool)
            changed += 1
        }
        config.syncStatus = L("%1$@ · 更新 %2$@ 个，待确认 %3$@ 个", Date().formatted(), changed, pending)
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func fetch(_ repo: String) throws -> Catalog {
        let pattern = #"^(https://|ssh://([A-Za-z0-9_]+@)?)[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?/[A-Za-z0-9_./~-]+$|^git@[A-Za-z0-9][A-Za-z0-9.-]*:[A-Za-z0-9_./~-]+$"#
        guard repo.range(of: pattern, options: .regularExpression) != nil else {
            throw Failure(message: L("请填写 HTTPS 或 SSH Git 地址，不要包含密码或令牌。"))
        }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        try git(["clone", "--bare", "--depth=1", "--single-branch", "--no-tags", "--", repo, "."], dir)
        return try read(repo, dir)
    }

    static func read(_ repo: String, _ dir: URL) throws -> Catalog {
        var result = Catalog(repository: repo)
        let list = try git(["ls-tree", "-z", "HEAD"], dir)
        var bytes = 0
        for item in list.split(separator: "\0") {
            let parts = item.split(separator: "\t", maxSplits: 1)
            guard parts.count == 2, parts[1].hasSuffix(".user.js") else { continue }
            let info = parts[0].split(separator: " ")
            guard info.count == 3, ["100644","100755"].contains(info[0]),
                  result.plugins.count < 100,
                  let length = Int(try git(["cat-file","-s",String(info[2])], dir).trimmingCharacters(in: .whitespacesAndNewlines)),
                  length <= 524288, bytes + length <= 8388608,
                  let source = try? git(["cat-file","blob",String(info[2])], dir),
                  let plugin = Plugin(String(parts[1]), source) else { result.skipped += 1; continue }
            bytes += length
            result.plugins.append(plugin)
        }
        return result
    }

    @discardableResult
    private static func git(_ args: [String], _ dir: URL) throws -> String {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        task.arguments = ["-c","core.hooksPath=/dev/null"] + args
        task.currentDirectoryURL = dir
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_ALLOW_PROTOCOL"] = "https:ssh"
        env["GIT_SSH_COMMAND"] = "/usr/bin/ssh -oBatchMode=yes -oConnectTimeout=12 -oStrictHostKeyChecking=yes"
        task.environment = env
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now()+60, execute: timeout)
        defer { timeout.cancel() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0, let text = String(data: data, encoding: .utf8) else {
            throw Failure(message: L("读取失败，请检查 Git、默认分支、网络和本机仓库访问权限。"))
        }
        return text
    }
}

extension Catalog {
    private static func cacheURL(_ repo: String) -> URL {
        let key = SHA256.hash(data: Data(repo.utf8)).map { String(format: "%02x", $0) }.joined()
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SpicyDog/Catalogs").appendingPathComponent(key)
    }

    func saveCache() {
        let url = Self.cacheURL(repository)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            if let indexData, let indexURL, plugins.allSatisfy({ $0.deferred }) {
                try JSONEncoder().encode([indexURL.absoluteString,indexData.base64EncodedString()]).write(to: url, options: .atomic)
                return
            }
            if plugins.contains(where: { $0.deferred }) { return }
            try JSONEncoder().encode(plugins.map { [$0.id, $0.source] }).write(to: url, options: .atomic)
        } catch { return }
    }

    static func cached(_ repo: String) -> Catalog? {
        guard let data = try? Data(contentsOf: cacheURL(repo)) else { return nil }
        if let parts = try? JSONDecoder().decode([String].self, from: data), parts.count == 2,
           let url = URL(string: parts[0]), let raw = Data(base64Encoded: parts[1]), let index = try? Index.parse(raw) {
            return Catalog(repository: repo, plugins: index.plugins.compactMap { Plugin(item: $0) }, title: index.name, indexData: raw, indexURL: url)
        }
        guard
              let pairs = try? JSONDecoder().decode([[String]].self, from: data) else { return nil }
        return Catalog(repository: repo, plugins: pairs.compactMap { $0.count == 2 ? Plugin($0[0], $0[1]) : nil })
    }
}

extension Catalog {
    static func displayName(_ address: String) -> String {
        let path = address.hasPrefix("git@") ? String(address.split(separator: ":", maxSplits: 1).last ?? "") : (URL(string: address)?.path ?? address)
        let name = path.split(separator: "/").suffix(2).joined(separator: "/")
        return name.hasSuffix(".git") ? String(name.dropLast(4)) : name
    }
}

struct RepositoryTrust: LocalizedError {
    let endpoint: String
    let digest: String
    let previous: String?
    var key: String { "RepoPin." + endpoint }
    var errorDescription: String? { previous == nil ? L("需要确认插件源的服务器证书。") : L("插件源证书已变更，已暂停下载。") }

    static func fingerprint(_ leaf: SecCertificate) -> String {
        SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02x", $0) }.joined()
    }

    func remember() {
        UserDefaults.standard.set(digest, forKey: key)
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var rejected: RepositoryTrust?
    private var receivedCertificate = false
    var didReceiveCertificate: Bool { lock.withLock { receivedCertificate } }
    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        urlSession(session, didReceive: challenge, completionHandler: completionHandler)
    }
    var pending: RepositoryTrust? { lock.withLock { rejected } }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = space.serverTrust else { completionHandler(.performDefaultHandling, nil); return }
        evaluate(trust, endpoint: space.host.lowercased() + ":" + String(space.port), completionHandler: completionHandler)
    }

    func evaluate(_ trust: SecTrust, endpoint: String,
                  completionHandler: (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        lock.withLock { receivedCertificate = true }
        let pin = UserDefaults.standard.string(forKey: "RepoPin." + endpoint)
        let trusted = SecTrustEvaluateWithError(trust, nil)
        if trusted && pin == nil { completionHandler(.performDefaultHandling, nil); return }
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        let hash = RepositoryTrust.fingerprint(leaf)
        guard pin == hash else {
            lock.withLock { rejected = RepositoryTrust(endpoint: endpoint, digest: hash, previous: pin) }
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

extension Catalog {
    struct Index: Decodable {
        struct Item: Decodable { let script: String; let name, version, url, author, description: String? }
        let name: String
        let version: Int
        let plugins: [Item]
        static func parse(_ data: Data) throws -> Self {
            guard let index = try? JSONDecoder().decode(Self.self, from: data),
                  index.version == 1, !index.name.isEmpty, index.plugins.count <= 100 else {
                throw Failure(message: L("请提供 V1 index.json 直链，最多 100 个插件。"))
            }
            var seen = Set<String>()
            for item in index.plugins {
                guard item.script.range(of: #"^plugins/[A-Za-z0-9_-]+\.user\.js\z"#, options: .regularExpression) != nil,
                      seen.insert(item.script.lowercased()).inserted else {
                    throw Failure(message: L("脚本路径重复或格式错误，应为 plugins/名称.user.js。"))
                }
            }
            return index
        }
    }

    static func sourceKey(_ input: String) -> String {
        let address = RepositoryURL.normalized(input)
        guard let url = URL(string: address), url.scheme == "https",
              !address.hasSuffix(".git"), !direct(address) else { return address }
        if address.hasSuffix(".json") { return address }
        return url.appendingPathComponent("index.json").absoluteString
    }

    static func direct(_ repo: String) -> Bool { repo.hasPrefix("https://") && repo.hasSuffix(".user.js") }

    static func resolve(_ repo: String, configuration config: URLSessionConfiguration = .ephemeral, approve: RepositoryURL.Approval? = nil) async throws -> Catalog {
        let single = direct(repo)
        if repo.hasSuffix(".git") || repo.hasPrefix("ssh://") || repo.hasPrefix("git@") {
            return try fetch(repo)
        }
        guard let url = URL(string: RepositoryURL.normalized(repo)) else {
            throw Failure(message: L("无效的仓库或脚本地址。"))
        }
        try RepositoryURL.validate(url)
        config.httpAdditionalHeaders = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 20
        let delegate = NoRedirect()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var remaining = 8388608
        func download(_ target: URL, limit: Int, hops: Int = 0) async throws -> (Data, URL) {
            try Task.checkCancellation()
            let stream: URLSession.AsyncBytes
            let response: URLResponse
            do { (stream, response) = try await session.bytes(from: target) }
            catch {
                if let pending = delegate.pending { throw pending }
                let failure = error as NSError
                if failure.domain == NSURLErrorDomain && ((-1206 ... -1200).contains(failure.code) || failure.code == -1022) {
                    if let host = target.host?.lowercased(),
                       UserDefaults.standard.string(forKey: "RepoPin." + host + ":" + String(target.port ?? 443)) != nil {
                        return (try await PinnedRepository.fetch(target, limit: limit), target)
                    }
                    let phase = delegate.didReceiveCertificate ? L("已收到服务器证书，TLS 验证未完成") : L("尚未收到证书，TLS 握手失败，请检查端口是否启用 HTTPS 及代理设置")
                    let detail = failure.userInfo["_kCFStreamErrorCodeKey"].map { " / " + String(describing: $0) } ?? ""
                    throw Failure(message: "\(target.host ?? "") · \(phase)（\(failure.code)\(detail)）")
                }
                throw error
            }
            guard let http = response as? HTTPURLResponse else { throw Failure(message: L("无效的 HTTP 响应。")) }
            if [301,302,303,307,308].contains(http.statusCode) {
                stream.task.cancel()
                guard let location = http.value(forHTTPHeaderField: "Location"),
                      let next = URL(string: location, relativeTo: target)?.absoluteURL else {
                    throw Failure(message: L("服务器未提供有效的跳转地址。"))
                }
                try await RepositoryURL.check(from: target, to: next, hops: hops, approve: approve)
                // Start a fresh GET without copying headers from the previous request.
                return try await download(next, limit: limit, hops: hops + 1)
            }
            guard http.statusCode == 200 else {
                throw Failure(message: L("无法读取 %1$@（HTTP %2$@），请检查文件路径和访问权限。", target.lastPathComponent, http.statusCode))
            }
            guard !["text/html","application/xhtml+xml"].contains(http.mimeType ?? "") else {
                throw Failure(message: L("返回了网页，请检查是否需要登录或改用文件直链。"))
            }
            var data = Data()
            for try await byte in stream {
                guard data.count < limit else { throw Failure(message: L("文件或仓库超过大小限制。")) }
                data.append(byte)
            }
            let prefix = String(decoding: data.prefix(512), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}"))).lowercased()
            guard !prefix.hasPrefix("<html"), !prefix.hasPrefix("<!doctype html") else {
                throw Failure(message: L("返回了网页，请检查登录状态或文件地址。"))
            }
            return (data, target)
        }
        var result = Catalog(repository: repo)
        var paths = [String]()
        if single { paths = [url.lastPathComponent] }
        else {
            var endpoint = repo.hasSuffix(".json") ? url : url.appendingPathComponent("index.json")
            if url.host?.lowercased() == "github.com" {
                let parts = url.path.split(separator: "/")
                guard parts.count == 2, url.port == nil, parts.allSatisfy({ $0.range(of: #"^[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil }) else {
                    throw Failure(message: L("请填写 GitHub 仓库首页或 Raw 文件地址。"))
                }
                let path = parts.joined(separator: "/")
                struct GitHub: Decodable { let default_branch: String }
                let (info, _) = try await download(URL(string: "https://api.github.com/repos/" + path)!, limit: 524288)
                let branch = try JSONDecoder().decode(GitHub.self, from: info).default_branch
                endpoint = URL(string: "https://raw.githubusercontent.com/" + path)! .appendingPathComponent(branch).appendingPathComponent("index.json")
            }
            let (raw, finalURL) = try await download(endpoint, limit: 524288)
            let index = try Index.parse(raw)
            result.indexData = raw
            result.indexURL = finalURL
            result.title = index.name
            for item in index.plugins {
                if let plugin = Plugin(item: item) { result.plugins.append(plugin) }
                else if item.name == nil && item.version == nil && item.url == nil { paths.append(item.script) }
                else { throw Failure(message: L("索引缺少有效 name、version 或 url： ") + item.script) }
            }
        }
        for path in paths {
            let target = single ? url : (result.indexURL ?? url).deletingLastPathComponent().appendingPathComponent(path)
            let (data, _) = try await download(target, limit: min(524288, remaining))
            remaining -= data.count
            guard let source = String(data: data, encoding: .utf8), let plugin = Plugin(path, source),
                  !plugin.metadata.matches.isEmpty else {
                throw Failure(message: L("%1$@ 无法安装，请检查 @name、@version、@url、@match 和脚本语法。", path))
            }
            result.plugins.append(plugin)
        }
        return result
    }
}
