import Foundation

struct UserScript: Codable, Identifiable, Equatable {
    var id = UUID()
    var enabled = true
    var source: String

    private enum CodingKeys: String, CodingKey { case id, enabled, source }

    init(enabled: Bool = true, source: String) {
        self.enabled = enabled
        self.source = source
    }

    var name: String { UserScriptMetadata(source).name ?? L("未命名脚本") }
    var validationError: String? { UserScriptMetadata(source).error }

    static let hnEntry = "https://news.ycombinator.com/"

    static var hnSample: UserScript? {
        guard let url = Bundle.main.url(forResource: "HN.user", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return UserScript(source: source)
    }

    static var cardTemplate: UserScript {
        UserScript(source: """
        // ==UserScript==
        \(L("// @name         网页工具卡适配"))
        // @version      1.0.0
        // @url          https://example.com/tasks
        // @match        https://example.com/tasks*
        // @run-at       document-end
        // @grant        GM_addStyle
        // ==/UserScript==

        \(L("// 1. 在网页检查器里找到列表根节点，替换 main[data-inbox]。"))
        \(L("// 2. 把 .site-toolbar、.site-list-item 等改成该页面真实的选择器。"))
        \(L("// 3. 先在 %1$@ px 宽度验收，再检查 %2$@ × %3$@ px 和更矮的视口。", ToolCardLayout.narrowContentWidth, ToolCardLayout.standardContentWidth, ToolCardLayout.standardContentHeight))
        \(L("// CSS 会命中之后异步插入的内容，保留原链接、按钮和确认弹窗。"))
        const root = 'main[data-inbox]';

        GM_addStyle(`
            @media (max-width: 420px) {
                \(L("/* 仅在目标列表出现时清除底色。按实际结构补充铺满卡片的外层容器；勿嵌套 :has()，root 含 :has() 时改用 JS 打 data-* 标记。 */"))
                html:has(${root}), body:has(${root}), ${root}, ${root} .site-list-item {
                    background: transparent !important;
                }
                \(L("/* Shadow DOM 需在内部样式中为 :host 和主容器设置透明背景。"))
                   \(L("保留按钮和弹窗底色，避免用 opacity 淡化整张卡片。 */"))
                ${root} {
                    \(L("/* 宿主固定浅色。color-scheme 不会阻止原站深色媒体查询，需覆盖实际子元素。 */"))
                    color-scheme: light !important;
                    --mnt-title: #172033;
                    --mnt-text: #263244;
                    --mnt-muted: #475569;
                    --mnt-accent: #175cd3;
                    --mnt-success: #067647;
                    --mnt-warning: #92400e;
                    --mnt-danger: #b42318;
                    color: var(--mnt-text) !important;
                    box-sizing: border-box;
                    width: 100%;
                    min-width: 0;
                    padding: 10px;
                    font: 13px/1.45 system-ui, sans-serif;
                }
                ${root} .site-toolbar,
                ${root} .site-actions {
                    display: flex;
                    gap: 6px;
                    flex-wrap: wrap;
                }
                ${root} .site-list-item {
                    min-width: 0;
                    padding-block: 9px;
                    border-bottom: 1px solid rgba(32,41,56,.15);
                    overflow-wrap: anywhere;
                }
                ${root} .site-meta {
                    color: var(--mnt-muted) !important;
                }
                ${root} .site-title {
                    color: var(--mnt-title) !important;
                    white-space: normal;
                    font-weight: 650;
                }
                ${root} a { color: var(--mnt-accent) !important; }
                ${root} .site-actions button {
                    min-height: 30px;
                    color: var(--mnt-text) !important;
                    background: rgba(255,255,255,.72) !important;
                    border: 1px solid rgba(30,41,59,.18);
                    border-radius: 7px;
                }
                ${root} .site-actions button:enabled:hover {
                    color: var(--mnt-accent) !important;
                    background: #fff !important;
                }
                ${root} .site-actions button:disabled {
                    color: var(--mnt-muted) !important;
                    background: #e6eaf0 !important;
                    -webkit-text-fill-color: currentColor;
                    opacity: 1;
                }
                ${root} .site-actions button:focus-visible {
                    outline: 2px solid var(--mnt-accent);
                    outline-offset: 1px;
                }
                \(L("/* 留一个纵向滚动区。若列表自带滚动分页，保留原滚动容器。 */"))
            }
        `);
        """)
    }

    static func migrate(javascript: String, css: String, path: String, enabled: Bool) -> UserScript {
        let pathLine = path.isEmpty ? "" : "// @notch-path   \(path)\n"
        let style = css.isEmpty ? "" : "GM_addStyle(\(javascriptString(css)));\n"
        return UserScript(enabled: enabled, source: """
        // ==UserScript==
        \(L("// @name         原有网站脚本"))
        \(pathLine)// @run-at       document-end
        // @grant        GM_addStyle
        // ==/UserScript==

        \(style)\(javascript)
        """)
    }

    func injection(for url: URL) -> (source: String, atStart: Bool)? {
        guard enabled else { return nil }
        let metadata = UserScriptMetadata(source)
        guard metadata.error == nil else { return nil }
        let options = InjectionOptions(
            address: url.absoluteString, path: metadata.path,
            matches: metadata.matches, exclusions: metadata.exclusions, idle: metadata.timing == .idle
        )
        guard let data = try? JSONEncoder().encode(options),
              let json = String(data: data, encoding: .utf8) else { return nil }
        let injection = """
        ((config, run) => {
            if (location.origin !== new URL(config.address).origin) return;

            const matches = config.matches.map(pattern => new RegExp(pattern));
            const exclusions = config.exclusions.map(pattern => new RegExp(pattern));
            const styles = new Set();
            let didRun = false;
            let pendingStyleMount;

            const inScope = () => {
                const address = location.href;
                if (matches.length && !matches.some(pattern => pattern.test(address))) return false;
                if (exclusions.some(pattern => pattern.test(address))) return false;
                if (!config.path) return true;
                const route = config.path.includes('#')
                    ? location.pathname + location.hash.split('?')[0] : location.pathname;
                const prefix = config.path.replace(/\\/+$/, '') || '/';
                return prefix === '/' || route === prefix || route.startsWith(prefix + '/');
            };

            const mountStyles = () => {
                if (!inScope()) {
                    for (const style of styles) style.remove();
                    return;
                }
                const parent = document.head || document.documentElement;
                if (!parent && !pendingStyleMount) {
                    pendingStyleMount = new MutationObserver(() => {
                        if (!document.documentElement) return;
                        pendingStyleMount.disconnect();
                        pendingStyleMount = null;
                        mountStyles();
                    });
                    pendingStyleMount.observe(document, { childList: true });
                }
                if (parent) {
                    for (const style of styles) if (!style.isConnected) parent.append(style);
                }
            };

            const execute = () => {
                if (didRun || !inScope()) return;
                didRun = true;
                run.call(window, css => {
                    const style = document.createElement('style');
                    style.textContent = css;
                    styles.add(style);
                    mountStyles();
                    return style;
                });
            };

            const refresh = () => {
                if (styles.size) mountStyles();
                if (!inScope() || didRun) return;
                if (config.idle && window.requestIdleCallback) {
                    window.requestIdleCallback(execute, { timeout: 1000 });
                } else {
                    execute();
                }
            };

            if (config.path || matches.length || exclusions.length) {
                window.addEventListener('popstate', refresh);
                window.addEventListener('hashchange', refresh);
                for (const method of ['pushState', 'replaceState']) {
                    const original = history[method];
                    history[method] = function (...args) {
                        const result = original.apply(this, args);
                        queueMicrotask(refresh);
                        return result;
                    };
                }
            }
            refresh();
        })(\(json), function (GM_addStyle) {
        \(metadata.code)
        });
        """
        return (injection, metadata.timing == .start)
    }

    private static func javascriptString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let string = String(data: data, encoding: .utf8) else { return "\"\"" }
        return string
    }

    private struct InjectionOptions: Encodable {
        let address: String
        let path: String
        let matches: [String]
        let exclusions: [String]
        let idle: Bool
    }
}

struct UserScriptMetadata {
    enum Timing: String { case start = "document-start", end = "document-end", idle = "document-idle" }
    var name: String?
    var timing: Timing = .end
    var path = ""
    var version: String?
    var summary: String?
    var author: String?
    var entry: String?
    var rules: [String] = []
    var excludedRules: [String] = []
    var matches: [String] = []
    var exclusions: [String] = []
    var error: String?
    let code: String

    init(_ source: String) {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "// ==UserScript==" }) else {
            code = source
            return
        }
        guard let end = lines[(start + 1)...].firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == "// ==/UserScript=="
        }) else {
            code = ""
            error = L("请用 // ==/UserScript== 结束脚本头。")
            return
        }
        code = (lines[..<start] + lines[(end + 1)...]).joined(separator: "\n")
        for line in lines[(start + 1)..<end] {
            let line = line.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("//") else { continue }
            let fields = line.dropFirst(2).split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard let key = fields.first, key.hasPrefix("@") else { continue }
            let value = fields.dropFirst().first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            switch key {
            case "@name": name = value.isEmpty ? nil : value
            case "@version": version = value
            case "@description": summary = value.isEmpty ? nil : value
            case "@author": author = value
            case "@url", "@spicydog-url":
                // Older cards can offer an explicit shortcut without changing injection.
                var suggestion = WebTool()
                suggestion.address = value
                if !value.contains("*"), suggestion.url != nil { entry = value }
            case "@match", "@exclude-match":
                guard let pattern = Self.matchPattern(value) else {
                    error = L("%1$@ 请使用例如 https://example.com/path* 的规则。", key)
                    return
                }
                if key == "@match" {
                    rules.append(value)
                    matches.append(pattern)
                } else {
                    excludedRules.append(value)
                    exclusions.append(pattern)
                }
            case "@exclude":
                excludedRules.append(value)
                exclusions.append("^\(Self.glob(value))$")
            case "@notch-path": path = value
            case "@run-at":
                guard let parsed = Timing(rawValue: value) else {
                    error = L("@run-at 支持 document-start、document-end 或 document-idle。")
                    return
                }
                timing = parsed
            case "@grant" where !["none", "GM_addStyle"].contains(value):
                error = L("当前支持的 @grant 为 none 或 GM_addStyle。")
                return
            case "@require", "@resource", "@include":
                error = L("当前不支持 %1$@。", key)
                return
            default: break
            }
        }
    }

    private static func matchPattern(_ value: String) -> String? {
        let pieces = value.components(separatedBy: "://")
        guard pieces.count == 2, ["*", "http", "https"].contains(pieces[0]),
              let slash = pieces[1].firstIndex(of: "/"), slash != pieces[1].startIndex else { return nil }
        let authority = String(pieces[1][..<slash])
        let parts = authority.split(separator: ":", omittingEmptySubsequences: false)
        guard let hostname = parts.first, !hostname.isEmpty, parts.count <= 2 else { return nil }
        let host: String
        if hostname == "*" {
            host = "[^/]+?"
        } else if hostname.hasPrefix("*.") {
            let base = hostname.dropFirst(2).lowercased()
            guard !base.isEmpty, !base.contains("*") else { return nil }
            host = "(?:[^/:]+\\.)*" + NSRegularExpression.escapedPattern(for: base)
        } else {
            guard !hostname.contains("*") else { return nil }
            host = NSRegularExpression.escapedPattern(for: hostname.lowercased())
        }
        let port: String
        if parts.count == 2 {
            guard let number = Int(parts[1]), (1...65535).contains(number) else { return nil }
            port = ":\(number)"
        } else {
            port = "(?::[0-9]+)?"
        }
        let scheme = pieces[0] == "*" ? "https?" : pieces[0]
        return "^\(scheme)://\(host)\(port)\(glob(String(pieces[1][slash...])))$"
    }

    private static func glob(_ value: String) -> String {
        value.components(separatedBy: "*")
            .map(NSRegularExpression.escapedPattern(for:)).joined(separator: ".*")
    }
}
