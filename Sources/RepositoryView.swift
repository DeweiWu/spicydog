import SwiftUI

extension Catalog: Identifiable {
    var id: String { repository }
}

struct RepositoryView: View {
    @Binding var draft: Configuration
    @Binding var catalog: Catalog?
    let openTools: () -> Void
    @State private var disconnecting = false
    @State private var lastRefresh: Date?
    @State private var notice = ""
    @State private var query = ""
    @State private var filter = 0
    @State private var expanded: String?
    @State private var address = ""
    @State private var managing = false
    @State private var loading = false
    @State private var message = ""
    @State private var connectionError = ""
    @State private var showingHN = false
    private static let hnImage = Bundle.main.url(forResource: "HN-preview", withExtension: "webp").flatMap { NSImage(contentsOf: $0) }
    @State private var addingExample = false
    private struct TrustPrompt: Identifiable {
        let id = UUID()
        let trust: RepositoryTrust
        let retry: () -> Void
    }
    @State private var prompt: TrustPrompt?
    @State private var preview: Catalog?
    @State private var selection: Plugin?
    @State private var request: Task<Void, Never>?
    @State private var generation = UUID()

    private var current: Catalog? { catalog?.repository == draft.repository ? catalog : nil }

    private var input: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var editing: Bool { managing || draft.repository == nil }
    private var plugins: [Plugin] { current?.plugins ?? [] }
    private var installedIDs: Set<String> {
        Set(draft.tools.compactMap { tool in
            guard let origin = tool.origin, origin.repository == draft.repository else { return nil }
            return origin.file
        })
    }

    private var unread: Set<String> {
        guard let repo = draft.repository else { return [] }
        return draft.snapshots[repo]?.unread ?? []
    }

    private func switchSource(_ repo: String) {
        var next = draft
        next.repository = repo
        draft = next
        catalog = nil
        address = repo
        managing = false
        message = ""
        notice = ""
        lastRefresh = nil
        query = ""
        filter = 0
        load(repo)
    }

    private func subscriptions(_ repo: String) -> some View {
        HStack {
            Menu {
                ForEach(draft.repositories, id: \.self) { source in
                    let added = draft.snapshots[source]?.unread.count ?? 0
                    let updates = draft.updateCount(source)
                    let name = draft.snapshots[source]?.name ?? Catalog.displayName(source)
                    Button {
                        if source != repo { switchSource(source) }
                    } label: {
                        Text((source == repo ? "✓ " : "") + name + L("  ·  新增 %1$@  ·  可更新 %2$@", added, updates))
                        Text(source)
                    }
                }
                Divider()
                Text(repo)
                if let checked = draft.snapshots[repo]?.checked ?? lastRefresh {
                    Text(L("上次刷新 ") + checked.formatted(date: .omitted, time: .shortened))
                }
                Text(L("启动时及每 6 小时检查更新"))
                Button(L("复制仓库地址")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(repo, forType: .string)
                }
                if !unread.isEmpty {
                    Button(L("标记新增为已读")) {
                        draft.snapshots[repo]?.unread.removeAll()
                        if filter == 3 { filter = 0 }
                    }
                }
                Button(L("管理工具卡"), action: openTools)
                Divider()
                Button(L("取消订阅…"), role: .destructive) { disconnecting = true }.disabled(loading)
            } label: {
                Text(current?.title ?? draft.snapshots[repo]?.name ?? Catalog.displayName(repo)).lineLimit(1)
            }.menuStyle(.borderlessButton).frame(maxWidth: 210, alignment: .trailing).help(repo)
            if loading {
                ProgressView().controlSize(.small)
            } else {
                Button { load(repo) } label: { Image(systemName: "arrow.clockwise").frame(width: 26, height: 26) }
                    .buttonStyle(.plain).help(L("刷新仓库")).accessibilityLabel(L("刷新仓库"))
            }
            Button {
                request?.cancel()
                generation = UUID()
                loading = false
                address = ""
                managing = true
                connectionError = ""
                notice = ""
            } label: {
                Label(L("添加仓库"), systemImage: "plus")
            }.buttonStyle(SettingsAction()).fixedSize().help(L("订阅新仓库或安装独立脚本"))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text(L("插件仓库")).font(.system(size: 21, weight: .bold)).foregroundStyle(SettingsStyle.ink).fixedSize()
                Spacer(minLength: 0)
                if let repo = draft.repository, !editing { subscriptions(repo) }
            }.frame(height: 66).padding(.bottom, -12)
            let singles = draft.tools.filter { Catalog.direct($0.origin?.repository ?? "") }
            if !singles.isEmpty {
                HStack {
                    Menu(L("独立脚本（%1$@）", singles.count) + (singles.contains { $0.origin.map(draft.hasUpdate) == true } ? L(" · 可更新") : "")) {
                        ForEach(singles) { item in
                            if let link = item.origin {
                                Button(item.displayName + " · v" + link.version + (draft.hasUpdate(link) ? L(" · 可更新") : L(" · 检查更新"))) {
                                    address = link.repository
                                    managing = draft.repository != nil
                                    load(link.repository)
                                }
                            }
                        }
                    }.fixedSize().disabled(loading)
                    Spacer()
                    Button(L("管理工具卡"), action: openTools).buttonStyle(.plain).foregroundStyle(SettingsStyle.accent).font(.callout.weight(.medium))
                }
            }
            if editing { connectionForm }
            if !editing && !message.isEmpty {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if !notice.isEmpty && (draft.repository == nil || editing) {
                HStack {
                    Label(notice, systemImage: "checkmark.circle.fill").lineLimit(2)
                    Spacer()
                    Button(L("查看工具卡"), action: openTools).buttonStyle(.link).fixedSize()
                }
            }
            if draft.repository != nil {
                if !editing { browser }
            } else { examples }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22).padding(.bottom, 16)
        .alert(L("取消订阅当前仓库？"), isPresented: $disconnecting) {
            Button(L("取消"), role: .cancel) {}
            Button(L("取消订阅"), role: .destructive) {
                var next = draft
                if let repo = next.repository { next.unsubscribe(repo) }
                next.syncStatus = nil
                draft = next
                catalog = nil
                address = ""
                managing = false
                message = ""
                notice = ""
                lastRefresh = nil
                query = ""; filter = 0
                if let remaining = next.repository { switchSource(remaining) }
            }
        } message: { Text(L("仅停止跟踪此仓库。已安装的工具卡会保留，重新订阅原地址后恢复更新检查。")) }
        .onAppear {
            managing = false
            address = draft.repository ?? ""
            if let repo = draft.repository { load(repo) }
        }
        .onChange(of: managing) { active in
            if !active, !loading, current == nil, let repo = draft.repository { load(repo) }
        }
        .onDisappear { request?.cancel(); generation = UUID(); loading = false }
        .alert(L("安装 Hacker News 热榜？"), isPresented: $addingExample) {
            Button(L("取消"), role: .cancel) {}
            Button(L("安装")) {
                guard let sample = UserScript.hnSample else { return }
                var item = WebTool()
                item.name = L("Hacker News 热榜")
                item.address = UserScript.hnEntry
                item.scripts = [sample]
                draft.tools.append(item)
                notice = L("已添加 Hacker News 热榜")
            }
        } message: { Text(L("将 Hacker News 首页整理为热榜工具卡，无需订阅仓库。")) }
        .alert(item: $prompt) { item in
            let trust = item.trust
            let changed = trust.previous != nil
            let warning = changed
                ? L("服务器证书与上次不同，可能已续签，也可能有人冒充此来源。请向管理员确认变更后再继续。")
                : L("系统无法验证此服务器。插件可以读取和修改已登录的网页，请只信任你确认的来源。")
            return Alert(title: Text(changed ? L("插件源证书已变更") : L("无法验证插件源证书")),
                         message: Text(trust.endpoint + "\n\n" + warning + L("\n\n辣狗将记住此证书，仅用于该地址的插件请求。")),
                         primaryButton: .cancel(Text(L("取消"))) {
                             if editing { connectionError = L("已取消连接，未更改信任设置。") }
                             else { message = L("已暂停下载，未更改信任设置。") }
                         },
                         secondaryButton: .destructive(Text(changed ? L("信任新证书并继续") : L("信任并继续"))) {
                             trust.remember()
                             item.retry()
                         })
        }
        .sheet(item: $selection) { plugin in
            if let repo = current?.repository { confirmation(plugin, repo) }
        }
        .sheet(item: $preview) { data in
            if Catalog.direct(data.repository), let plugin = data.plugins.first {
                confirmation(plugin, data.repository)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        repositoryMark
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("订阅预览")).font(.callout).foregroundStyle(.secondary)
                            Text(data.title ?? Catalog.displayName(data.repository)).font(.title2.bold()).lineLimit(1)
                            Text(data.repository).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        }
                        Spacer()
                    }
                    Divider()
                    HStack {
                        Text(L("%1$@ 个插件", data.plugins.count)).font(.headline)
                        Spacer()
                        Text(L("订阅后可逐个安装")).foregroundStyle(.secondary)
                    }
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(data.plugins) { item in
                                HStack(spacing: 12) { identity(item); Spacer(minLength: 0) }
                                    .padding(12).background(plate)
                            }
                        }.padding(1)
                    }.frame(height: min(312, CGFloat(data.plugins.count) * 100 + 8))
                    Text(L("订阅后自动跟踪新增插件和版本变化，不会自动安装插件。")).font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        Button(L("取消")) { preview = nil }.keyboardShortcut(.cancelAction)
                        Button(L("订阅仓库")) {
                            var next = draft
                            next.subscribe(data)
                            next.syncStatus = nil
                            draft = next
                            preview = nil
                            query = ""; filter = 0
                            accept(data)
                        }.buttonStyle(.borderedProminent)
                    }
                }.padding(22).frame(width: 510)
            }
        }
    }

    private func confirmation(_ plugin: Plugin, _ repo: String) -> some View {
        let old = draft.tools.first { $0.origin?.repository == repo && $0.origin?.file == plugin.id }
        return PluginConfirmation(plugin: plugin, old: old, repository: repo) { tool in
            var next = draft
            if let i = next.tools.firstIndex(where: { $0.id == tool.id }) { next.tools[i] = tool }
            else { next.tools.append(tool) }
            next.snapshots[repo]?.unread.remove(plugin.id)
            if filter == 3 && next.snapshots[repo]?.unread.isEmpty == true { filter = 0 }
            draft = next
            notice = (old != nil ? L("已保存 ") : L("已添加到工具卡 · ")) + tool.displayName
            selection = nil
            preview = nil
            managing = false
            address = draft.repository ?? ""
        }
    }

    private func accept(_ data: Catalog) {
        message = ""
        var next = draft
        next.record(data)
        draft = next
        lastRefresh = Date()
        catalog = data
        address = data.repository
        managing = false
        Task.detached(priority: .utility) { data.saveCache() }
    }

    private var plate: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
    }

    private var repositoryMark: some View {
        Image(systemName: "square.stack.3d.up.fill").font(.system(size: 23))
            .foregroundStyle(SettingsStyle.accent).frame(width: 42, height: 42)
            .background(SettingsStyle.canvas, in: RoundedRectangle(cornerRadius: 13))
    }

    private var connectionForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                if !managing, let logo = AppBrand.logo {
                    Image(nsImage: logo).resizable().scaledToFit().frame(width: 70, height: 70)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(managing ? L("添加仓库或安装脚本") : L("订阅仓库或安装脚本")).font(.system(size: 19, weight: .bold))
                    Text(managing ? L("可同时订阅多个仓库，也可单独安装脚本。") : L("粘贴仓库或脚本链接，预览后再决定是否添加。"))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    TextField(L("仓库地址"), text: $address, prompt: Text(L("输入 HTTPS 地址或 Git 仓库地址")))
                        .textFieldStyle(.plain).disabled(loading)
                        .onChange(of: address) { _ in connectionError = "" }
                        .onSubmit { if !loading && !input.isEmpty && input != draft.repository { load(input) } }
                    if input.isEmpty {
                        Button(L("粘贴")) { address = NSPasteboard.general.string(forType: .string) ?? "" }.buttonStyle(.link)
                    } else {
                        Button { address = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).disabled(loading).help(L("清空地址"))
                    }
                }.padding(.horizontal, 11).frame(height: 36)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(connectionError.isEmpty ? Color.primary.opacity(0.14) : .red))
                if managing || loading {
                    Button(L("取消")) {
                        request?.cancel()
                        generation = UUID()
                        loading = false
                        managing = false
                        connectionError = ""
                        if let repo = draft.repository { address = repo }
                    }
                }
                Button(loading ? L("解析中…") : L("预览")) { load(input) }.controlSize(.large)
                    .buttonStyle(.borderedProminent).disabled(loading || input.isEmpty || input == draft.repository)
            }

            if !connectionError.isEmpty {
                Label(connectionError, systemImage: "exclamationmark.circle.fill").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            } else {
                Text(L("支持仓库首页、index.json、脚本直链及 GitHub、GitLab 文件页")).font(.callout).foregroundStyle(.secondary)
            }
            if managing && input == draft.repository { Text(L("这就是当前仓库。")).foregroundStyle(.secondary) }
            if loading { ProgressView().progressViewStyle(.linear) }
        }.padding(18).background(SettingsStyle.wash, in: RoundedRectangle(cornerRadius: 16))
    }

    private var examples: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let sample = UserScript.hnSample {
                    Text(L("内置示例")).font(.headline)
                    HStack(spacing: 20) {
                        if let image = Self.hnImage {
                            Button { showingHN = true } label: {
                                Image(nsImage: image).resizable().scaledToFit().frame(height: 166)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(alignment: .bottomTrailing) {
                                        Image(systemName: "plus.magnifyingglass").foregroundStyle(.white)
                                            .padding(6).background(.black.opacity(0.6), in: Circle()).padding(6)
                                    }
                            }.buttonStyle(.plain).help(L("放大查看效果")).accessibilityLabel(L("查看 Hacker News 效果图"))
                            .sheet(isPresented: $showingHN) {
                                VStack(spacing: 12) {
                                    HStack {
                                        Text(L("Hacker News 热榜")).font(.headline)
                                        Spacer()
                                        Button(L("关闭")) { showingHN = false }.keyboardShortcut(.cancelAction)
                                    }
                                    Image(nsImage: image).resizable().scaledToFit()
                                        .frame(maxHeight: min(540, (NSScreen.main?.visibleFrame.height ?? 720) - 190))
                                }.padding(16).frame(width: 490)
                            }
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Hacker News 热榜")).font(.title3.bold())
                            Text(L("浏览首页文章、得分和评论，无需订阅仓库。")).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            if draft.tools.contains(where: { $0.scripts.contains { $0.source == sample.source } }) {
                                Button(L("查看工具卡"), action: openTools)
                            } else { Button(L("安装示例")) { addingExample = true }.buttonStyle(.borderedProminent) }
                        }
                        Spacer(minLength: 0)
                    }.padding(14).background(plate)
                }
                DisclosureGroup(L("如何获取地址？")) {
                    Text(L("输入静态仓库目录或 GitHub 仓库首页，会自动查找 index.json。单个脚本可粘贴 GitHub 或 GitLab.com 文件页、Raw 地址或 HTTPS 直链。Git 克隆请用 .git 或 SSH 地址。"))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                }
            }.padding(.top, 12)
        }
    }

    private func tab(_ title: String, _ count: Int, _ value: Int) -> some View {
        Button { filter = value } label: {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 12, weight: .medium))
                if count > 0 && (value == 2 || value == 3) { Text(String(count)).font(.caption.bold()) }
            }
            .foregroundStyle(filter == value ? SettingsStyle.accent : SettingsStyle.muted)
            .frame(height: 36).contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if filter == value { Capsule().fill(SettingsStyle.accent).frame(height: 2) }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    private var browser: some View {
        let ids = installedIDs
        let local = plugins.filter { ids.contains($0.id) }
        let updates = local.filter { plugin in
            guard let version = installed(plugin)?.origin?.version else { return false }
            return plugin.version.compare(version, options: .numeric) == .orderedDescending
        }
        let fresh = plugins.filter { unread.contains($0.id) }
        let candidates = filter == 3 ? fresh : filter == 1 ? local : filter == 2 ? updates : plugins
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = candidates.filter { item in
            term.isEmpty || [item.name, item.address, item.metadata.author ?? "", item.metadata.summary ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(term)
        }
        return VStack(alignment: .leading, spacing: 0) {
            if current != nil {
                HStack {
                HStack(spacing: 16) {
                    tab(L("全部"), plugins.count, 0)
                    tab(L("新增"), fresh.count, 3)
                    tab(L("已安装"), local.count, 1)
                    tab(L("可更新"), updates.count, 2)
                }.fixedSize()
                Spacer(minLength: 2)
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(L("搜索插件"), text: $query).textFieldStyle(.plain)
                    if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain) }
                }.font(.callout).frame(maxWidth: 150).padding(7).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                }
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if shown.isEmpty {
                            Text(!term.isEmpty ? L("没有匹配的插件，试试其他关键词。") : filter == 3 ? L("没有未读的新插件。") : filter == 1 ? L("还没有安装此仓库的插件。") : filter == 2 ? L("当前仓库没有可用更新。") : L("仓库中暂无可用插件。"))
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 18)
                        }
                        ForEach(shown) { plugin in
                            if plugin.id != shown.first?.id { Divider().padding(.leading, 52) }
                            row(plugin).padding(.vertical, 12).padding(.horizontal, 2)
                        }
                        if let count = current?.skipped, count > 0 {
                            Text(L("有 %1$@ 个文件不符合插件要求，已跳过。", count)).font(.callout).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4).padding(.trailing, 6)
                }.id(String(filter) + term)
            }
            if !notice.isEmpty {
                HStack {
                    Text(notice).font(.callout).lineLimit(1)
                    Spacer()
                    Button(L("管理工具卡"), action: openTools).buttonStyle(.plain).foregroundStyle(SettingsStyle.accent)
                    Button { notice = "" } label: { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel(L("关闭提示"))
                }.padding(.top, 10)
            }
        }
        .onChange(of: draft.repository) { _ in expanded = nil }
        .onChange(of: filter) { _ in expanded = nil }
    }

    private func installed(_ plugin: Plugin) -> WebTool? {
        draft.tools.first { $0.origin?.file == plugin.id && $0.origin?.repository == draft.repository }
    }

    private func row(_ plugin: Plugin) -> some View {
        let old = installed(plugin)
        let same = old.map { tool in
            guard let link = tool.origin, tool.scripts.count == 1, tool.address == plugin.address,
                  Plugin.hash(tool.scripts[0].source) == link.digest else { return false }
            return plugin.deferred ? link.version == plugin.version : tool.scripts[0].source == plugin.source
        } ?? false
        let open = expanded == plugin.id
        let summary = plugin.metadata.summary ?? ""
        let host = URL(string: plugin.address)?.host ?? plugin.address
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { expanded = open ? nil : plugin.id }
                } label: {
                    HStack(spacing: 12) {
                        monogram(plugin)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(plugin.name).font(.system(size: 14, weight: .semibold)).lineLimit(open ? nil : 1)
                                Image(systemName: "chevron.right").font(.caption.bold()).rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
                                if unread.contains(plugin.id) {
                                    Text(L("新增")).font(.caption.bold()).foregroundStyle(SettingsStyle.accent).fixedSize()
                                }
                            }
                            Text(summary.isEmpty ? host : summary).font(.callout).foregroundStyle(SettingsStyle.muted).lineLimit(open ? nil : 1)
                        }
                        Spacer(minLength: 0)
                        if same { Text(L("已安装")).font(.callout).foregroundStyle(SettingsStyle.muted).fixedSize() }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint(open ? L("收起插件信息") : L("展开插件信息和设置"))
                if !same {
                    Button(old.map { plugin.version.compare($0.origin?.version ?? "", options: .numeric) == .orderedDescending ? L("更新") : L("核对版本") } ?? L("安装")) {
                        inspect(plugin)
                    }.buttonStyle(SettingsAction()).disabled(loading).fixedSize()
                }
            }
            if open {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(["v" + plugin.version, plugin.metadata.author].compactMap { $0 }.joined(separator: "  ·  "))
                        Text(plugin.address).lineLimit(1).truncationMode(.middle).help(plugin.address).textSelection(.enabled)
                        if !same, let link = old?.origin { Text(L("本地 v") + link.version) }
                    }.font(.callout).foregroundStyle(SettingsStyle.muted)
                    Spacer(minLength: 0)
                    if same, let item = old, let link = item.origin {
                        Toggle(L("自动更新"), isOn: Binding(get: { link.subscribed }, set: { enabled in
                            guard let i = draft.tools.firstIndex(where: { $0.id == item.id }) else { return }
                            draft.tools[i].origin?.subscribed = enabled
                        })).toggleStyle(.switch).controlSize(.small).fixedSize()
                        .help(L("关闭后仍会检查更新，需手动确认安装新版"))
                    }
                    Button(L("查看详情")) { inspect(plugin) }.buttonStyle(SettingsAction()).disabled(loading).fixedSize()
                }.padding(12).background(SettingsStyle.rail, in: RoundedRectangle(cornerRadius: 10)).padding(.leading, 50)
            }
        }
    }

    private func monogram(_ item: Plugin) -> some View {
            Text(String(item.name.prefix(1)).uppercased())
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(SettingsStyle.ink)
                .frame(width: 38, height: 38)
                .background(SettingsStyle.rail, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.06)))
    }

    private func identity(_ item: Plugin) -> some View {
        let host = URL(string: item.address)?.host ?? item.address
        let author = item.metadata.author ?? ""
        return HStack(spacing: 12) {
            monogram(item)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(item.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).help(item.name)
                    Text("v" + item.version).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let summary = item.metadata.summary, !summary.isEmpty { Text(summary).font(.callout).foregroundStyle(SettingsStyle.muted).lineLimit(2).help(summary) }
                Text(host + (author.isEmpty ? "" : "  ·  " + author)).font(.system(size: 11)).foregroundStyle(SettingsStyle.muted).lineLimit(1)
            }
        }
    }

    private func inspect(_ plugin: Plugin) {
        guard let current else { return }
        if !plugin.deferred { selection = plugin; return }
        loading = true
        message = ""
        let token = UUID()
        generation = token
        request = Task { @MainActor in
            defer { if generation == token { loading = false } }
            do {
                let full = try await current.materialize(plugin, approve: { Self.confirmRedirect($0, $1) })
                guard generation == token else { return }
                selection = full
            } catch let trust as RepositoryTrust {
                if generation == token { prompt = TrustPrompt(trust: trust) { inspect(plugin) } }
            } catch { if generation == token { message = error.localizedDescription } }
        }
    }

    @MainActor private static func confirmRedirect(_ from: URL, _ to: URL) -> Bool {
        guard !Task.isCancelled else { return false }
        let alert = NSAlert()
        alert.messageText = L("允许本次跨站下载？")
        alert.informativeText = L("来源：%1$@\n目标：%2$@\n请确认你信任目标站点。后台更新不会自动授权。", from.absoluteString, to.absoluteString)
        alert.addButton(withTitle: L("取消"))
        alert.addButton(withTitle: L("允许一次"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func load(_ entered: String) {
        let inputAddress = RepositoryURL.normalized(entered)
        // Retain the original subscription identity for equivalent directory/index URLs.
        let repo = draft.tools.compactMap(\.origin).first {
            Catalog.sourceKey($0.repository) == Catalog.sourceKey(inputAddress)
        }?.repository ?? inputAddress
        if editing, !Catalog.direct(repo), let existing = draft.repositories.first(where: { Catalog.sourceKey($0) == Catalog.sourceKey(repo) }) {
            if existing == draft.repository { managing = false; address = existing; notice = L("已订阅此仓库") }
            else { switchSource(existing) }
            return
        }
        request?.cancel()
        let token = UUID()
        generation = token
        notice = ""
        loading = true
        connectionError = ""
        if !editing { message = "" }
        request = Task { @MainActor in
            defer { if token == generation { loading = false } }
            if repo == draft.repository && current == nil {
                let saved = await Task.detached { Catalog.cached(repo) }.value
                guard !Task.isCancelled, token == generation else { return }
                catalog = saved
            }
            let result: Result<Catalog, Error>
            do { result = .success(try await Catalog.resolve(repo, approve: { Self.confirmRedirect($0, $1) })) }
            catch { result = .failure(error) }
            guard !Task.isCancelled, token == generation else { return }
            switch result {
            case .success(let data):
                guard !data.plugins.isEmpty || data.indexURL != nil || repo == draft.repository else {
                    connectionError = L("未找到可安装的插件，请确认仓库地址或联系作者。"); return
                }
                if Catalog.direct(repo) && draft.trackedSources.contains(repo) {
                    var next = draft
                    next.record(data)
                    draft = next
                }
                if repo != draft.repository { preview = data }
                else { accept(data) }
            case .failure(let trust as RepositoryTrust):
                prompt = TrustPrompt(trust: trust) { load(repo) }
            case .failure(let error):
                if editing { connectionError = (managing && !Catalog.direct(repo) ? L("添加失败，现有订阅不受影响。") : "") + error.localizedDescription }
                else { message = error.localizedDescription }
            }
        }
    }
}

private struct PluginConfirmation: View {
    let plugin: Plugin
    let old: WebTool?
    let repository: String
    let install: (WebTool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var automatic = false
    @State private var showLocal = false

    private var identical: Bool {
        old?.scripts.count == 1 && old?.scripts.first?.source == plugin.source &&
        old?.address == plugin.address && old?.origin?.digest == Plugin.hash(plugin.source)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(plugin.name).font(.title2.bold()).lineLimit(2)
            if let summary = plugin.metadata.summary { Text(summary).lineLimit(2) }
            if let author = plugin.metadata.author { Text(L("作者 · ") + author).lineLimit(1) }
            Text("v" + plugin.version + "  ·  " + repository).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle).help(repository).textSelection(.enabled)
            Label(L("此插件可读取和修改你登录后看到的网页。请确认你信任它的来源。"), systemImage: "lock.shield")
            Text(L("打开网址 · ") + plugin.address).lineLimit(2).help(plugin.address).textSelection(.enabled)
            Text(L("生效范围 · ") + (plugin.metadata.rules.isEmpty ? L("打开网址的同源页面") : plugin.metadata.rules.joined(separator: L("、")))).lineLimit(2).foregroundStyle(.secondary)
            if let old, !identical {
                Text(L("本地版本 v") + (old.origin?.version ?? "") + " · " + old.address).textSelection(.enabled)
                Text(L("继续将替换本地脚本和打开网址。")).foregroundStyle(.red)
            }
            if !identical {
                Toggle(L("自动安装此插件的新版本"), isOn: $automatic).toggleStyle(.switch)
                Text(automatic ? L("检测到新版时自动安装。本地修改过的脚本需手动确认。") : L("默认检查更新，发现新版后由你确认安装。")).font(.callout).foregroundStyle(.secondary)
            }
            DisclosureGroup(L("查看完整范围与源码")) {
                VStack(alignment: .leading) {
                    ScrollView { Text(plugin.metadata.rules.isEmpty ? L("打开网址的同源页面") : plugin.metadata.rules.joined(separator: L("、"))).textSelection(.enabled) }.frame(maxHeight: 44)
                    if old != nil && !identical {
                        Picker(L("版本"), selection: $showLocal) {
                            Text(L("仓库")).tag(false)
                            Text(L("本地")).tag(true)
                        }.pickerStyle(.segmented)
                    }
                    ScrollView {
                        Text(verbatim: showLocal ? old?.scripts.map(\.source).joined(separator: "\n") ?? "" : plugin.source)
                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    }.frame(height: 138)
                }
            }
            HStack {
                Spacer()
                Button(identical ? L("关闭") : L("取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                if !identical {
                    Button(old == nil ? L("确认安装") : L("确认替换")) {
                        install(plugin.install(repository, subscribed: automatic, over: old ?? WebTool()))
                    }.buttonStyle(.borderedProminent)
                }
            }
        }.padding(22).frame(width: 510)
        .onAppear { automatic = old?.origin?.subscribed ?? false }
    }
}
