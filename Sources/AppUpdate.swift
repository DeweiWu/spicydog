import AppKit
import CryptoKit
import SwiftUI

struct AppRelease: Codable {
    struct Envelope: Codable { let payload, signature: Data }
    let version, notes: String
    let build: Int
    let sha256: Data
    static let base = "https://github.com/nimingzhang/spicydog/releases/"
    static func verified(_ data: Data, key: Data) throws -> Self {
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        let verifier = try Curve25519.Signing.PublicKey(rawRepresentation: key)
        guard verifier.isValidSignature(envelope.signature, for: envelope.payload) else { throw Failure.signature }
        let release = try JSONDecoder().decode(Self.self, from: envelope.payload)
        guard release.version.range(of: #"^[0-9]+[.][0-9]+[.][0-9]+$"#, options: .regularExpression) != nil,
              release.sha256.count == 32, release.build > 0 else { throw Failure.signature }
        return release
    }
    func isNewer(than current: Int) -> Bool { build > current }
    func verifyImage(_ url: URL) throws {
        guard Data(SHA256.hash(data: try Data(contentsOf: url, options: .mappedIfSafe))) == sha256 else { throw Failure.signature }
    }
    enum Failure: String, LocalizedError {
        case signature = "更新签名或文件校验失败，已停止安装。"
        case missing = "尚未找到正式更新清单，请稍后再试。"
        case network = "无法从 GitHub 获取更新，请检查网络后重试。"
        case install = "无法安装更新。请确认已将辣狗拖入可写的应用程序目录，或手动下载安装。"
        var errorDescription: String? { rawValue }
    }
    static func fetch(_ path: String, limit: Int) async throws -> URL {
        let request = URLRequest(url: URL(string: base + path)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        let (file, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https",
              let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else {
            try? FileManager.default.removeItem(at: file)
            if (response as? HTTPURLResponse)?.statusCode == 404 { throw Failure.missing }
            throw Failure.network
        }
        return file
    }
    func stage(at target: URL) async throws -> URL {
        let fm = FileManager.default
        let parent = target.deletingLastPathComponent()
        guard target.pathExtension == "app", !target.path.hasPrefix("/Volumes/"),
              fm.isWritableFile(atPath: parent.path), fm.isWritableFile(atPath: target.path) else { throw Failure.install }
        let image = try await Self.fetch("download/v" + version + "/SpicyDog.dmg", limit: 100_000_000)
        defer { try? fm.removeItem(at: image) }
        return try prepare(image, parent: parent)
    }
    func prepare(_ image: URL, parent: URL) throws -> URL {
        try verifyImage(image)
        let fm = FileManager.default
        let dir = parent.appendingPathComponent(".SpicyDog-" + UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var success = false
        defer { if !success { try? fm.removeItem(at: dir) } }
        let mount = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let candidate = dir.appendingPathComponent("new.app")
        func run(_ tool: String, _ args: [String]) throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            try p.run()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw Failure.install }
        }
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-readonly", "-nobrowse", "-mountpoint", mount.path, image.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", "-quiet", mount.path]) }
        try run("/usr/bin/ditto", [mount.appendingPathComponent("辣狗.app/Contents").path, candidate.appendingPathComponent("Contents").path])
        try run("/usr/bin/codesign", ["--verify", "--strict", candidate.path])
        guard let info = Bundle(url: candidate)?.infoDictionary,
              let currentID = Bundle.main.bundleIdentifier, !currentID.isEmpty,
              info["CFBundleIdentifier"] as? String == currentID,
              info["CFBundleVersion"] as? String == String(build),
              info["CFBundleShortVersionString"] as? String == version,
              info["UpdatePublicKey"] as? String == Bundle.main.infoDictionary?["UpdatePublicKey"] as? String
        else { throw Failure.install }
        success = true
        return dir
    }
}

@MainActor
final class AppUpdate: ObservableObject {
    static let shared = AppUpdate()
    @Published private(set) var status = ""
    private var manual = false
    func start() {
        UserDefaults.standard.register(defaults: ["autoAppUpdates": true])
        scheduled()
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            Task { @MainActor in AppUpdate.shared.scheduled() }
        }
    }
    private func scheduled() {
        let prefs = UserDefaults.standard
        if prefs.bool(forKey: "autoAppUpdates"), Date().timeIntervalSince1970 - prefs.double(forKey: "lastAppCheck") >= 86400 {
            check(false)
        }
    }
    func check(_ requested: Bool = true) {
        if requested { manual = true }
        guard status.isEmpty else { return }
        status = "正在检查…"
        Task {
            defer { status = ""; manual = false }
            do {
                let info = Bundle.main.infoDictionary
                guard let raw = info?["UpdatePublicKey"] as? String, let key = Data(base64Encoded: raw),
                      let build = Int(info?["CFBundleVersion"] as? String ?? "") else { throw AppRelease.Failure.signature }
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastAppCheck")
                let file = try await AppRelease.fetch("latest/download/update.json", limit: 65536)
                defer { try? FileManager.default.removeItem(at: file) }
                let release = try AppRelease.verified(Data(contentsOf: file), key: key)
                let prefs = UserDefaults.standard
                guard release.isNewer(than: build) else {
                    if manual { alert("已是最新版本", AppBrand.version) }
                    return
                }
                if !manual && prefs.integer(forKey: "skipAppBuild") == release.build { return }
                let choice = alert("发现辣狗 v" + release.version, String(release.notes.prefix(600)) + "\n更新后将自动重启，请先保存设置。", ["立即更新", "稍后提醒", "跳过此版本"])
                if choice == .alertThirdButtonReturn { prefs.set(release.build, forKey: "skipAppBuild") }
                guard choice == .alertFirstButtonReturn else { return }
                manual = true
                status = "正在下载并验证…"
                let target = Bundle.main.bundleURL
                let dir = try await release.stage(at: target)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/bash")
                p.arguments = ["-c", Self.installer, "update", String(ProcessInfo.processInfo.processIdentifier), dir.path, target.path]
                p.currentDirectoryURL = URL(fileURLWithPath: "/")
                do { try p.run() } catch { try? FileManager.default.removeItem(at: dir); throw error }
                NSApp.terminate(nil)
            } catch {
                if manual { alert("更新未完成", error.localizedDescription) }
            }
        }
    }
    @discardableResult private func alert(_ title: String, _ text: String, _ buttons: [String] = ["好"]) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        buttons.forEach { a.addButton(withTitle: $0) }
        return a.runModal()
    }
    static let installer = #"""
    set -eu
    export PATH=/usr/bin:/bin
    for i in {1..150}; do kill -0 "$1" 2>/dev/null || break; sleep .1; done
    if kill -0 "$1" 2>/dev/null; then exit 1; fi
    cd "$2"
    test -d "$3" && test ! -L "$3" && test ! -e old.app
    codesign --verify --strict new.app || { open "$3"; exit 1; }
    mv "$3" old.app || { open "$3"; exit 1; }
    if ! mv new.app "$3"; then mv old.app "$3"; open "$3"; exit 1; fi
    if open "$3"; then
        sleep 4
        if ps -U "$(id -un)" -o command= | grep -F -e "$3/Contents/MacOS/SpicyDog" | grep -v grep >/dev/null; then
            cd /
            rm -rf "$2/old.app"
            rmdir "$2"
            exit 0
        fi
    fi
    mv "$3" failed.app
    mv old.app "$3"
    open "$3"
    """#
}

struct UpdateControls: View {
    @ObservedObject private var updater = AppUpdate.shared
    @AppStorage("autoAppUpdates") private var automatic = true
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button(updater.status.isEmpty ? "检查更新…" : updater.status) { updater.check() }
                .disabled(!updater.status.isEmpty)
            Toggle("自动检查更新", isOn: $automatic).toggleStyle(.checkbox)
        }.font(.callout).padding(.bottom, 16)
    }
}
