import Foundation

enum CardAccent: String, Codable, CaseIterable {
    case peach, mint, sky, lavender, honey, rose, aqua, lime

    static func suggested(for tools: [WebTool]) -> CardAccent {
        let counts = tools.reduce(into: [CardAccent: Int]()) { counts, tool in
            if let color = tool.accent { counts[color, default: 0] += 1 }
        }
        return allCases.min { counts[$0, default: 0] < counts[$1, default: 0] } ?? .peach
    }
}

extension Notification.Name {
    static let cardRefreshChanged = Notification.Name("cardRefreshChanged")
}

struct WebTool: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var address = ""
    var enabled = true
    var refreshOnOpen = true
    var accent: CardAccent?
    var origin: PluginOrigin?
    var scripts: [UserScript] = []

    var url: URL? {
        guard let components = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }

    var displayName: String {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? (url?.host ?? L("新工具")) : title
    }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case id, name, address, enabled, scripts, origin, accent, refreshOnOpen
    }

    private enum LegacyKeys: String, CodingKey {
        case scriptsEnabled, path, javascript, css
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        accent = try? fields.decode(CardAccent.self, forKey: .accent)
        origin = try fields.decodeIfPresent(PluginOrigin.self, forKey: .origin)
        id = try fields.decode(UUID.self, forKey: .id)
        name = try fields.decode(String.self, forKey: .name)
        address = try fields.decode(String.self, forKey: .address)
        enabled = try fields.decode(Bool.self, forKey: .enabled)
        refreshOnOpen = try fields.decodeIfPresent(Bool.self, forKey: .refreshOnOpen) ?? true
        if let existing = try fields.decodeIfPresent([UserScript].self, forKey: .scripts) {
            scripts = existing
            return
        }
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        let javascript = try legacy.decodeIfPresent(String.self, forKey: .javascript) ?? ""
        let css = try legacy.decodeIfPresent(String.self, forKey: .css) ?? ""
        let path = try legacy.decodeIfPresent(String.self, forKey: .path) ?? ""
        if !javascript.isEmpty || !css.isEmpty {
            scripts = [UserScript.migrate(
                javascript: javascript, css: css, path: path,
                enabled: try legacy.decodeIfPresent(Bool.self, forKey: .scriptsEnabled) ?? false
            )]
        }
    }
}

struct PanelPreferences: Codable, Equatable {
    var hoverEnabled = true
    var hoverOnFlatScreens: Bool?
    var hoverDelay = 0.25
    var autoHide = true
    var hideDelay = 0.50
    var showMenuBarIcon: Bool?
    var notchMascot: Bool?
    var dimDesktop: Bool?
    var glassTransparency: Double?
    var transparency: Double { min(0.8, max(0, glassTransparency ?? 0.25)) }
    var shortcut: PanelShortcut?
}

struct PanelShortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let keyLabel: String
}

struct Configuration: Codable, Equatable {
    var tools: [WebTool] = [] {
        didSet { Self.assignMissingColors(&tools) }
    }

    private static func assignMissingColors(_ tools: inout [WebTool]) {
        for i in tools.indices where tools[i].accent == nil {
            let color = CardAccent.suggested(for: tools)
            tools[i].accent = color
        }
    }
    // Keep the legacy field as the selected source only.
    var repository: String?
    var repositories: [String] = []
    var snapshots: [String: SourceSnapshot] = [:]
    var syncStatus: String?
    var panel = PanelPreferences()

    init() {}

    private enum CodingKeys: String, CodingKey { case tools, panel, repository, syncStatus, repositories, snapshots }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        repository = try fields.decodeIfPresent(String.self, forKey: .repository)
        repositories = try fields.decodeIfPresent([String].self, forKey: .repositories) ?? []
        if let repository, !repositories.contains(repository) { repositories.append(repository) }
        if repository == nil { repository = repositories.first }
        snapshots = try fields.decodeIfPresent([String: SourceSnapshot].self, forKey: .snapshots) ?? [:]
        syncStatus = try fields.decodeIfPresent(String.self, forKey: .syncStatus)
        tools = try fields.decodeIfPresent([WebTool].self, forKey: .tools) ?? []
        panel = try fields.decodeIfPresent(PanelPreferences.self, forKey: .panel) ?? PanelPreferences()
        Self.assignMissingColors(&tools)
    }
}

final class ConfigurationStore {
    private let defaults: UserDefaults
    private let key = "webToolConfiguration"
    private let backupKey = "webToolConfigurationBackup"
    private(set) var value: Configuration
    private(set) var loadWarning: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: key) else {
            value = Configuration()
            return
        }
        do {
            value = try JSONDecoder().decode(Configuration.self, from: data)
        } catch {
            value = Configuration()
            if defaults.object(forKey: backupKey) == nil { defaults.set(data, forKey: backupKey) }
            loadWarning = L("配置无法读取，原始数据已保留，暂不写入以免覆盖工具、脚本和订阅。")
            try? FileHandle.standardError.write(contentsOf: Data("SpicyDog: configuration decode failed: \(error)\n".utf8))
        }
    }

    func update(_ value: Configuration) {
        // Leave the stored bytes in place until a version that can decode them is running.
        guard loadWarning == nil else { return }
        self.value = value
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}

extension WebTool {
    mutating func applyScript(_ script: UserScript) {
        scripts = [script]
        guard script.source.contains("// ==/UserScript==") else { return }
        let meta = UserScriptMetadata(script.source)
        guard meta.error == nil else { return }
        if name.isEmpty, let title = meta.name { name = title }
        if address.isEmpty, let entry = meta.entry { address = entry }
    }
}

struct SourceSnapshot: Codable, Equatable {
    var name: String
    var versions: [String: String]
    var unread: Set<String>
    var checked: Date
}

extension Notification.Name {
    static let catalogChecked = Notification.Name("SpicyDog.catalogChecked")
}

extension Configuration {
    var trackedSources: Set<String> {
        Set(repositories).union(tools.compactMap { tool in
            guard let address = tool.origin?.repository, Catalog.direct(address) else { return nil }
            return address
        })
    }

    mutating func subscribe(_ catalog: Catalog) {
        if !repositories.contains(catalog.repository) { repositories.append(catalog.repository) }
        repository = catalog.repository
        record(catalog)
    }

    mutating func unsubscribe(_ address: String) {
        repositories.removeAll { $0 == address }
        snapshots[address] = nil
        if repository == address { repository = repositories.first }
    }

    mutating func record(_ catalog: Catalog) {
        let source = catalog.repository
        guard trackedSources.contains(source) else { return }
        let versions = Dictionary(catalog.plugins.map { ($0.id, $0.version) }, uniquingKeysWith: { _, v in v })
        var unread = Set<String>()
        if let old = snapshots[source], !Catalog.direct(source) {
            unread = old.unread.intersection(versions.keys).union(Set(versions.keys).subtracting(old.versions.keys))
            for tool in tools where tool.origin?.repository == source {
                if let file = tool.origin?.file { unread.remove(file) }
            }
        }
        snapshots[source] = SourceSnapshot(name: catalog.title ?? Catalog.displayName(source),
            versions: versions, unread: unread, checked: Date())
    }

    func hasUpdate(_ link: PluginOrigin) -> Bool {
        guard trackedSources.contains(link.repository),
              let latest = snapshots[link.repository]?.versions[link.file] else { return false }
        return latest.compare(link.version, options: .numeric) == .orderedDescending
    }

    func updateCount(_ source: String) -> Int {
        tools.compactMap(\.origin).filter { $0.repository == source && hasUpdate($0) }.count
    }

    var pluginBadge: Int {
        trackedSources.reduce(0) { $0 + (snapshots[$1]?.unread.count ?? 0) + updateCount($1) }
    }
}
