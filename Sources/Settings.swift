import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsStyle {
    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
    static let canvas = adaptive(0xFDFCFB, 0x202020)
    static let rail = adaptive(0xF4F1ED, 0x292725)
    static let ink = adaptive(0x392C24, 0xF6E7D6)
    static let accent = adaptive(0x995024, 0xFFB880)
    static let wash = adaptive(0xF8EFE4, 0x372E27)
    static let muted = adaptive(0x706B65, 0xB7B2AC)
}

struct SettingsAction: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label.font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 13).frame(height: 28)
            .foregroundStyle(primary ? SettingsStyle.canvas : SettingsStyle.accent)
            .background(primary ? SettingsStyle.ink : SettingsStyle.wash, in: RoundedRectangle(cornerRadius: 8))
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.65 : 1)
    }
}

struct SettingsView: View {
    private enum Section: CaseIterable, Identifiable {
        case panel, tools, repository
        var title: String {
            switch self {
            case .panel: L("通用")
            case .tools: L("工具卡")
            case .repository: L("插件仓库")
            }
        }
        var id: Self { self }
        var icon: String {
            switch self {
            case .panel: "gearshape"
            case .tools: "rectangle.stack"
            case .repository: "shippingbox"
            }
        }
    }

    @State private var draft: Configuration
    @State private var section: Section = .panel
    @State private var editing: WebTool?
    @State private var pendingRemoval: WebTool?
    @State private var hasFlatScreen = NSScreen.screens.contains { $0.safeAreaInsets.top == 0 }
    @State private var cache: Catalog?
    @State private var error: String?
    @State private var recorder: Any?
    @State private var recording = false
    @State private var recordingHint: String?
    let onSave: (Configuration) -> String?

    init(configuration: Configuration, shortcutWarning: String?, onSave: @escaping (Configuration) -> String?) {
        _draft = State(initialValue: configuration)
        _error = State(initialValue: shortcutWarning)
        self.onSave = onSave
    }

    private var config: Binding<Configuration> {
        Binding(get: { draft }, set: { next in
            guard next != draft else { return }
            error = onSave(next)
            if error == nil { draft = next }
        })
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if section != .repository {
                    HStack {
                        Text(section.title).font(.system(size: 21, weight: .bold)).foregroundStyle(SettingsStyle.ink)
                        if section == .tools {
                            Text(L("%1$@ 个已启用", draft.tools.filter(\.enabled).count)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if section == .tools {
                            Button {
                                var item = WebTool()
                                item.accent = .suggested(for: draft.tools)
                                editing = item
                            } label: { Label(L("添加工具卡"), systemImage: "plus") }
                                .buttonStyle(SettingsAction(primary: true)).keyboardShortcut("n")
                        }
                    }.padding(.horizontal, 22).frame(height: 66)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red).padding(.horizontal, 22)
                }
                switch section {
                case .panel: panelSettings
                case .tools:
                    toolSettings
                    CardAdaptationGuide()
                        .padding(.horizontal, 22).padding(.vertical, 12)
                case .repository: RepositoryView(draft: config, catalog: $cache) { section = .tools }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 760, minHeight: 560)
        .background(SettingsStyle.canvas)
        .tint(SettingsStyle.accent)
        .accentColor(SettingsStyle.accent)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            hasFlatScreen = NSScreen.screens.contains { $0.safeAreaInsets.top == 0 }
        }
        .onReceive(NotificationCenter.default.publisher(for: .catalogChecked)) { event in
            guard let listing = event.object as? Catalog else { return }
            draft.record(listing)
            if draft.repository == listing.repository { cache = listing }
        }
        .onReceive(NotificationCenter.default.publisher(for: .cardRefreshChanged)) { event in
            guard let item = event.object as? WebTool,
                  let index = draft.tools.firstIndex(where: { $0.id == item.id }) else { return }
            draft.tools[index].refreshOnOpen = item.refreshOnOpen
        }
        .onDisappear(perform: stopRecording)
        .sheet(item: $editing) { original in
            ToolEditor(original: original, repository: original.origin.flatMap { draft.trackedSources.contains($0.repository) ? $0.repository : nil }, isNew: !draft.tools.contains { $0.id == original.id }) { item in
                var next = draft
                if let i = next.tools.firstIndex(where: { $0.id == item.id }) { next.tools[i] = item }
                else { next.tools.append(item) }
                if let failure = onSave(next) { return failure }
                draft = next
                error = nil
                editing = nil
                return nil
            }
        }
        .alert(L("移除工具卡？"), isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }), presenting: pendingRemoval) { item in
            Button(L("取消"), role: .cancel) {}
            Button(L("移除"), role: .destructive) { config.wrappedValue.tools.removeAll { $0.id == item.id } }
        } message: { item in Text(L("「%1$@」和本地脚本将被删除，无法撤销。", item.displayName)) }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(nsImage: AppBrand.logo ?? NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 41, height: 41)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppBrand.name)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text(AppBrand.version)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 16)
            ForEach(Section.allCases) { item in
                Button {
                    stopRecording()
                    section = item
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.icon).frame(width: 18)
                        Text(item.title)
                        Spacer()
                        if item == .repository && draft.pluginBadge > 0 {
                            Text(String(draft.pluginBadge)).font(.caption.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Color.accentColor, in: Capsule())
                        }
                    }
                    .font(.system(size: 13, weight: section == item ? .semibold : .regular))
                    .foregroundStyle(section == item ? SettingsStyle.canvas : SettingsStyle.ink)
                    .padding(.horizontal, 10).padding(.vertical, 9)
                    .background(section == item ? SettingsStyle.ink : .clear,
                                in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(section == item ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 12).padding(.top, 22)
        .frame(width: 171)
        .background(SettingsStyle.rail)
    }

    private var panelSettings: some View {
        Form {
            SwiftUI.Section(L("唤起方式")) {
                LabeledContent(L("面板快捷键")) {
                    if let recordingHint { Text(recordingHint).foregroundStyle(.secondary) }
                    Button(recording ? L("取消录入") : draft.panel.shortcut?.display ?? L("设置快捷键")) {
                        if recording { stopRecording() } else { startRecording() }
                    }
                    if draft.panel.shortcut != nil && !recording {
                        Button(L("清除")) { config.wrappedValue.panel.shortcut = nil }
                    }
                }
                Toggle(L("鼠标悬停时展开"), isOn: config.panel.hoverEnabled)
                if draft.panel.hoverEnabled {
                    if hasFlatScreen {
                        Toggle(L("在无刘海屏幕顶部中央也能展开"), isOn: Binding(
                            get: { draft.panel.hoverOnFlatScreens == true },
                            set: { config.wrappedValue.panel.hoverOnFlatScreens = $0 }))
                    }
                    Toggle(isOn: Binding(get: { draft.panel.notchMascot ?? true },
                                         set: { config.wrappedValue.panel.notchMascot = $0 })) {
                        Label(L("刘海探头 · 实验"), systemImage: "pawprint.fill")
                        Text(L("辣狗从刘海左侧探头，鼻子上的数字表示已启用的卡片数。仅适用于刘海屏。"))
                    }
                    speed(L("展开速度"), config.panel.hoverDelay, [0.15, 0.25, 0.65])
                }
                Toggle(L("鼠标移开后自动收起"), isOn: config.panel.autoHide)
                if draft.panel.autoHide {
                    speed(L("收起速度"), config.panel.hideDelay, [0.2, 0.5, 1.0])
                }
            }
            SwiftUI.Section(L("外观")) {
                Toggle(L("显示菜单栏图标"), isOn: Binding(
                    get: { draft.panel.showMenuBarIcon ?? true },
                    set: { config.wrappedValue.panel.showMenuBarIcon = $0 }))
                .help(L("开启后仍看不到图标？请在系统设置 → 菜单栏 → 允许在菜单栏显示中开启辣狗。"))
                Toggle(L("展开时压暗桌面"), isOn: Binding(
                    get: { draft.panel.dimDesktop ?? true },
                    set: { config.wrappedValue.panel.dimDesktop = $0 }))
                HStack(spacing: 12) {
                    Text(L("背景透明度"))
                    Slider(value: Binding(get: { draft.panel.transparency }, set: { config.wrappedValue.panel.glassTransparency = $0 }), in: 0...0.8, step: 0.05)
                        .accessibilityLabel(L("背景透明度"))
                    Text(draft.panel.transparency.formatted(.percent)).monospacedDigit().frame(width: 40)
                    Button(L("还原")) { config.wrappedValue.panel.glassTransparency = nil }
                }
                ZStack {
                    LinearGradient(colors: [Color(red: 0.54, green: 0.31, blue: 0.24), Color(red: 0.95, green: 0.70, blue: 0.42), Color(red: 0.52, green: 0.63, blue: 0.59)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    if draft.panel.dimDesktop ?? true { Color.black.opacity(0.36) }
                    HStack {
                        Image(systemName: "rectangle.stack.fill").foregroundStyle(SettingsStyle.accent)
                        Text(L("工具卡预览")).foregroundStyle(.black).fontWeight(.medium)
                        Spacer()
                        Image(systemName: "ellipsis").foregroundStyle(.black.opacity(0.65))
                    }
                    .padding(12).background(Color.white.opacity(pow(1 - draft.panel.transparency / 0.8, 3)))
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 10)).padding(14)
                    .environment(\.colorScheme, .light)
                }.frame(height: 76).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            UpdateControls()
        }.formStyle(.grouped).scrollContentBackground(.hidden).toggleStyle(.switch)
    }

    private func speed(_ title: String, _ delay: Binding<Double>, _ values: [Double]) -> some View {
        LabeledContent(title) {
            Picker(title, selection: Binding(get: {
                values.indices.min { abs(values[$0] - delay.wrappedValue) < abs(values[$1] - delay.wrappedValue) } ?? 1
            }, set: { delay.wrappedValue = values[$0] })) {
                Text(L("快")).tag(0)
                Text(L("标准")).tag(1)
                Text(L("慢")).tag(2)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 192)
        }
    }

    private var toolSettings: some View {
        List {
            if draft.tools.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "rectangle.stack").font(.largeTitle).foregroundStyle(.secondary)
                    Text(L("还没有工具卡")).font(.headline)
                    Text(L("添加常用网页，或从插件仓库挑选工具。")).foregroundStyle(.secondary)
                    Button(L("浏览插件仓库")) { section = .repository }
                }.frame(maxWidth: .infinity).padding(.vertical, 55)
            }
            ForEach(draft.tools) { item in
                HStack(spacing: 12) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).help(L("拖动排序"))
                    Button { editing = item } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.origin != nil ? "shippingbox.fill" : item.scripts.isEmpty ? "globe" : "chevron.left.forwardslash.chevron.right")
                                .foregroundStyle(SettingsStyle.accent).frame(width: 36, height: 36)
                                .background(SettingsStyle.wash, in: RoundedRectangle(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    if let accent = item.accent {
                                        Circle().fill(Color(nsColor: accent.swatch.color))
                                            .frame(width: 10, height: 10).help(accent.swatch.name)
                                    }
                                    Text(item.displayName).fontWeight(.semibold).lineLimit(1)
                                }
                                if let host = item.url?.host, host != item.displayName {
                                    Text(host).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                            if let link = item.origin {
                                if draft.hasUpdate(link) {
                                    Text(L("可更新")).font(.callout).foregroundStyle(Color.accentColor)
                                } else if !draft.trackedSources.contains(link.repository) {
                                    Text(L("更新暂停")).font(.callout).foregroundStyle(.secondary)
                                } else if link.subscribed {
                                    Text(L("自动安装新版")).font(.callout).foregroundStyle(.secondary)
                                }
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(L("编辑工具卡"))
                    Toggle(L("显示") + item.displayName, isOn: Binding(get: { item.enabled }, set: { active in
                        if let i = draft.tools.firstIndex(where: { $0.id == item.id }) { config.wrappedValue.tools[i].enabled = active }
                    })).labelsHidden().toggleStyle(.switch)
                    Menu {
                        Button(L("编辑…")) { editing = item }
                        Button(L("上移")) { move(item.id, -1) }.disabled(item.id == draft.tools.first?.id)
                        Button(L("下移")) { move(item.id, 1) }.disabled(item.id == draft.tools.last?.id)
                        Divider()
                        Button(L("移除…"), role: .destructive) { pendingRemoval = item }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).fixedSize().accessibilityLabel(item.displayName + L("的更多操作"))
                }.padding(.vertical, 10).listRowBackground(Color.clear)
            }.onMove { offsets, target in config.wrappedValue.tools.move(fromOffsets: offsets, toOffset: target) }
        }.listStyle(.inset(alternatesRowBackgrounds: false))
        .scrollContentBackground(.hidden).padding(.horizontal, 12)
    }

    private func move(_ id: UUID, _ offset: Int) {
        guard let i = draft.tools.firstIndex(where: { $0.id == id }), draft.tools.indices.contains(i + offset) else { return }
        config.wrappedValue.tools.swapAt(i, i + offset)
    }

    private func startRecording() {
        recordingHint = L("按下组合键，或按 Esc 取消。")
        recording = true
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stopRecording()
            } else if let shortcut = PanelShortcut(event: event) {
                config.wrappedValue.panel.shortcut = shortcut
                stopRecording()
            } else {
                recordingHint = L("组合键请包含 ⌘、⌃ 或 ⌥。")
            }
            return nil
        }
    }

    private func stopRecording() {
        if let recorder { NSEvent.removeMonitor(recorder) }
        recorder = nil
        recording = false
        recordingHint = nil
    }

}

private struct ToolEditor: View {
    let original: WebTool
    let repository: String?
    let isNew: Bool
    let commit: (WebTool) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var tool: WebTool
    @State private var error: String?
    @State private var advanced = false
    @State private var discard = false

    init(original: WebTool, repository: String?, isNew: Bool, commit: @escaping (WebTool) -> String?) {
        self.original = original
        self.repository = repository
        self.isNew = isNew
        self.commit = commit
        _tool = State(initialValue: original)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isNew ? L("添加工具卡") : L("编辑工具卡")).font(.title2.bold())
                Spacer()
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    field(L("打开网址"), value: $tool.address, placeholder: "https://example.com")
                    field(L("名称（选填）"), value: $tool.name, placeholder: tool.url?.host ?? L("默认使用网站域名"))
                    accentPicker
                    Toggle(isOn: $tool.refreshOnOpen) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("展开时自动刷新")).fontWeight(.medium)
                            Text(L("关闭后，再次展开会保留当前页面，适合音乐播放等场景。"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }.toggleStyle(.switch)
                    if let link = tool.origin {
                        Text("v" + link.version + " · " + link.repository).lineLimit(2).truncationMode(.middle).textSelection(.enabled).foregroundStyle(.secondary)
                        Toggle(L("自动安装新版"), isOn: Binding(get: { tool.origin?.subscribed == true }, set: { tool.origin?.subscribed = $0 }))
                            .toggleStyle(.switch).disabled(!Catalog.direct(link.repository) && link.repository != repository && !link.subscribed)
                        if !Catalog.direct(link.repository) && link.repository != repository {
                            Text(L("已取消订阅，重新订阅原仓库后恢复检查更新。")).foregroundStyle(.secondary)
                        } else if link.subscribed && (tool.address != link.address || tool.scripts.count != 1 || tool.scripts.first.map({ Plugin.hash($0.source) }) != link.digest) {
                            Text(L("已修改网址或脚本，后续版本需要手动确认。")).foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack {
                        Text(L("适配脚本")).fontWeight(.medium)
                        Text(tool.scripts.isEmpty ? L("未配置") : tool.scripts.contains(where: \.enabled) ? L("已启用") : L("已停用")).foregroundStyle(.secondary)
                        Spacer()
                        Button(advanced ? L("收起") : tool.scripts.isEmpty ? L("添加脚本") : L("编辑脚本")) { advanced.toggle() }
                    }
                    if advanced {
                        scriptSettings($tool)
                        CardAdaptationGuide()
                    }
                }.padding(20)
            }
            Divider()
            HStack {
                if let error { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                Spacer()
                Button(L("取消")) { if tool == original { dismiss() } else { discard = true } }.keyboardShortcut(.cancelAction)
                Button(isNew ? L("添加") : L("保存"), action: save).keyboardShortcut(.defaultAction)
            }.padding(16)
        }
        .frame(width: 570, height: advanced ? 540 : 500)
        .onReceive(NotificationCenter.default.publisher(for: .cardRefreshChanged)) { event in
            guard let item = event.object as? WebTool, item.id == tool.id else { return }
            tool.refreshOnOpen = item.refreshOnOpen
        }
        .interactiveDismissDisabled(tool != original)
        .alert(L("放弃本次修改？"), isPresented: $discard) {
            Button(L("继续编辑"), role: .cancel) {}
            Button(L("放弃修改"), role: .destructive) { dismiss() }
        }
    }

    private func save() {
        var item = tool
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.address = item.address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.url != nil, !item.address.contains("*") else { error = L("请填写完整的 HTTP 或 HTTPS 网址。"); return }
        item.scripts.removeAll { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let issue = item.scripts.compactMap(\.validationError).first { error = issue; advanced = true; return }
        error = commit(item)
    }

    private var accentPicker: some View {
        HStack(spacing: 10) {
            Text(L("底边颜色")).fontWeight(.medium)
            ForEach(CardAccent.allCases, id: \.self) { accent in
                let selected = tool.accent == accent
                Button { tool.accent = accent } label: {
                    Circle().fill(Color(nsColor: accent.swatch.color))
                        .frame(width: 23, height: 23)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.black.opacity(0.75))
                            }
                        }
                        .padding(3)
                        .overlay(Circle().stroke(selected ? Color.primary.opacity(0.65) : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain).help(accent.swatch.name)
                .accessibilityLabel(accent.swatch.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text((tool.accent ?? .peach).swatch.name).foregroundStyle(.secondary)
        }
    }

    private func scriptSettings(_ tool: Binding<WebTool>) -> some View {
        let value = tool.wrappedValue
        return VStack(alignment: .leading, spacing: 9) {
            if value.scripts.isEmpty {
                HStack {
                    Button(L("粘贴脚本")) {
                        guard let source = NSPasteboard.general.string(forType: .string), !source.isEmpty else { error = L("剪贴板中没有脚本文本。"); return }
                        setScript(UserScript(source: source), on: tool)
                    }
                    Button(L("导入 JS…")) { importScript(tool) }
                    Button(L("编写脚本")) { setScript(UserScript(source: ""), on: tool) }
                }
                Text(L("留空即可打开普通网页。脚本中的 @name 和 @url 可自动补全空白字段。"))
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(tool.scripts) { script in
                    let meta = UserScriptMetadata(script.wrappedValue.source)
                    VStack(alignment: .leading, spacing: 4) {
                        Label(L("脚本生效范围"), systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                        Text(meta.rules.isEmpty ? L("默认网址的所有同源页面") : meta.rules.joined(separator: "、"))
                        Text(L("仅在同源页面运行。编辑 @match 可调整范围，默认页也可以不匹配。"))
                            .font(.caption)
                        if let suggested = meta.entry, suggested != value.address {
                            Button(L("将脚本建议的网址设为首页 · ") + suggested) {
                                tool.address.wrappedValue = suggested
                            }.buttonStyle(.link)
                        }
                        if !meta.excludedRules.isEmpty { Text(L("排除　") + meta.excludedRules.joined(separator: "、")) }
                        if !meta.path.isEmpty { Text(L("路径　") + meta.path) }
                        if let issue = meta.error { Text(issue).foregroundStyle(.red) }
                    }
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    scriptEditor(script, tool: tool)
                }
            }
        }
    }

    private func importScript(_ tool: Binding<WebTool>) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.javaScript]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { setScript(UserScript(source: try String(contentsOf: url, encoding: .utf8)), on: tool) }
        catch { self.error = L("无法读取脚本，请选择 UTF-8 编码的 JS 文件。") }
    }

    private func setScript(_ script: UserScript, on tool: Binding<WebTool>) {
        tool.wrappedValue.applyScript(script)
        error = nil
    }

    private func scriptEditor(_ script: Binding<UserScript>, tool: Binding<WebTool>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Toggle(L("启用脚本"), isOn: script.enabled).toggleStyle(.switch)
                if script.wrappedValue.source.isEmpty && tool.wrappedValue.scripts.count == 1 {
                    Button(L("粘贴脚本")) { setScript(UserScript(source: NSPasteboard.general.string(forType: .string) ?? ""), on: tool) }
                    Button(L("使用模板")) {
                        // Never set the card's homepage to the example URL.
                        script.wrappedValue = UserScript.cardTemplate
                        error = nil
                    }
                }
                Spacer()
                iconButton(L("移除脚本"), icon: "trash", enabled: true) {
                    let id = script.wrappedValue.id
                    tool.wrappedValue.scripts.removeAll { $0.id == id }
                    error = nil
                }
            }
            if script.wrappedValue.source.isEmpty {
                Text(L("粘贴完整 UserScript。发布时必填 @name、@version、@url 和 @match。安装时会自动使用 @url 作为打开网址。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextEditor(text: Binding(get: { script.wrappedValue.source }, set: { source in
                var updated = script.wrappedValue
                updated.source = source
                if tool.wrappedValue.scripts.count == 1 { setScript(updated, on: tool) }
                else { script.wrappedValue = updated }
            }))
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 220)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
                .accessibilityLabel(L("注入脚本源码"))
        }
        .id(script.wrappedValue.id)
    }

    private func field(_ title: String, value: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            TextField(title, text: value, prompt: Text(placeholder))
                .textFieldStyle(.roundedBorder).labelsHidden()
        }
    }

    private func iconButton(_ title: String, icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 18) }
            .disabled(!enabled).help(title).accessibilityLabel(title)
    }

}

@MainActor
struct ScriptGenerationGuide {
    static let shared = ScriptGenerationGuide()
    let content = L("用户在工作中短暂唤起卡片，目标是 3 秒看懂结果，1～2 次点击完成常用操作。优先遵守用户指定的字段和操作。逐项判断删掉后会不会影响理解或操作。首屏保留核心结果、决策依据和必要筛选，长描述点开看，低频功能留在原站。默认隐藏网站导航、广告、重复标题和装饰图，保留登录、授权、确认和报错。")
    let scenarios = """
    \(L("按任务选择布局，只选相关建议，不添加原站没有的数据。"))
    \(L("• 看板优先一屏展示核心数字、单位、统计周期和切换入口，按需保留对比，省略次要图表。"))
    \(L("• 任务列表突出任务名、负责人、状态和优先级，避免整张表格搬入。"))
    \(L("• 热榜以排名和标题为主，按需保留热度，省略大图。监控优先显示异常、影响范围、时间和处理入口。"))
    \(L("• 查询工具先展示输入框和结果，收起高级选项。其他场景按用户目标决定信息顺序。"))
    """
    let visual = L("沿用 macOS 系统字体。建议核心数字 22～28px，标题 13～14px 半粗，正文 12～13px，辅助信息 11～12px。内边距 8～12px，组内间距 4～6px，组间 8～12px。用字重、间距和细分隔线分层，避免多层卡片、重阴影和装饰渐变。")
    let actions = L("常用操作紧邻对应内容，按钮高约 28～32px，用短动词标明动作。悬停只预览，点击才执行，保留原站确认并显示执行结果。状态同时用文字表达。")
    let glass = L("页面和列表透出宿主毛玻璃，不再叠加模糊或整页白底。复杂背景下可为文字局部加浅色衬底。输入框、按钮和选中态保留必要底色，菜单和弹窗用近乎不透明的浅底。")
    let theme = L("宿主固定浅色毛玻璃，系统深色时仍用浅色。不要用 prefers-color-scheme、matchMedia 或原站主题自动切换。根节点声明 color-scheme: light，它无法阻止原站深色媒体查询。")
    let colors = L("沿用模板局部色板，显式设置标题、正文、辅助文字和链接颜色。检查原站变量、子元素、-webkit-text-fill-color、占位符及 SVG 的 fill/stroke，单色图标可用 currentColor。按钮、标签、悬停、焦点、禁用和选中态都要检查前景与背景，保留焦点提示。")
    let layers = L("只在目标区域出现时清除 html、body、应用外层和列表底色。禁止嵌套使用 :has()，复杂容器由 JS 命中后在 html 与目标节点打 data-* 标记再匹配样式。避免全局通配重置、整体 opacity 和滤镜。单独处理 Shadow DOM 内部及挂到根节点外的业务弹窗，勿误伤登录页。")
    let limits = L("内容区通常为 %1$@ × %2$@ CSS px，兼容 %3$@ px 宽和更矮窗口。按实际可用宽度布局，窄时网格转单列，标题换行，操作组放不下就移至下方。避免横向滚动，不用裁切或整体缩放掩盖溢出。", ToolCardLayout.standardContentWidth, ToolCardLayout.standardContentHeight, ToolCardLayout.narrowContentWidth)
    let scope = L("发布脚本必须声明 @name、@version（如 1.0.0）、@url 和 @match。@url 必须填写安装后默认打开的完整 HTTP 或 HTTPS 网址，不能含通配符。@match 单独指定脚本生效的同源页面，可写多条，不能代替 @url。样式只作用于目标区域。异步加载的内容也要适配，脚本重复执行时不能重复添加元素。")
    let links = """
    \(L("链接跳转首选 SpicyDog.openInBrowser(url)。文章、任务详情等默认在系统浏览器打开，保留卡片当前状态。在用户点击时同步调用，仅传入不含账号密码的 HTTP/HTTPS 网址。接管原链接时用 event.preventDefault() 阻止默认跳转，避免原站事件重复打开。"))
    \(L("仅在外部打开不适用且任务需要留在卡内时使用同窗口跳转。脚本必须适配跳转后的页面，不能只适配首页。整页跳转用 @match 覆盖同源目标页，单页应用监听路由和内容变化，切换时清理上一页的样式与事件。确保目标页在卡片内可读、可滚动、关键操作可用，有明确的返回入口，返回后恢复筛选和滚动位置。无法适配的详情页优先外部打开。登录、授权和表单提交保留原站流程。"))
    """
    let behavior = L("复用原站链接、按钮和事件，保留一个主要纵向滚动区及原分页触发机制。处理加载中、空数据、失败和登录失效，找不到目标时保留原页面。筛选和异步更新尽量局部刷新，避免闪动和宽度变化，详情返回保留滚动位置。避免高频轮询和反复扫描整页。")
    let checks = L("检查标准、窄版和矮窗口下的首屏、长文本、列表末项、筛选、异步刷新、详情返回和重复注入，验证外链只打开一次且卡片保持原状，卡内跳转逐页验证布局、操作和返回后的状态恢复。系统浅色和深色下分别检查低、高透明度与明暗桌面，确认空白处透出玻璃，文字、图标和弹窗均可读。明确区分实测、静态检查和待验证项。")

    var prompt: String {
        return """
        \(L("请把目标网页适配为 macOS 顶部的%1$@工具卡，交付可直接粘贴到「编辑适配脚本」的完整 .user.js。脚本在 WKWebView 已打开的网页中运行，直接调整原 DOM 和样式。", AppBrand.name))

        \(L("先判断用户要看什么、做什么，检查真实页面的加载、事件、主题和滚动结构。缺少关键资料时只问必要问题，包括默认网址、主要任务或脱敏 HTML（含外层、滚动区、按钮和典型内容）。不要凭截图猜选择器。信息充分时简述首屏布局、保留和折叠的内容，直接给代码，无需等待确认。"))

        \(L("信息取舍"))
        \(content)
        \(scenarios)

        \(L("运行环境"))
        \(L("只注入与默认打开网址同源的主框架。用原生 JavaScript 和 DOM API，优先通过 GM_addStyle 注入 CSS，确需处理动态节点时再使用 MutationObserver。"))
        \(L("异步重构首屏时，在脚本开始立即设置 document.documentElement.dataset.spicydogReady = \"false\"，首屏内容、空态或错误态完成渲染后改为 \"true\"。不要等待非首屏数据。客户端在导航完成后最多额外等待 3 秒。"))
        \(L("@grant 仅支持 GM_addStyle 或 none，不支持 @require、@resource、@include。默认沿用模板的 document-end，异步内容可能稍后才出现。"))

        \(L("配色硬性要求"))
        \(theme)
        \(colors)

        \(L("布局与交互"))
        \(visual)
        \(glass)
        \(actions)
        \(links)

        \(L("适配建议和约束"))
        \(limits)
        \(scope)
        \(layers)
        \(behavior)

        \(L("内置开发模板"))
        \(L("模板只示范局部样式和元数据，按场景改写布局，删除无关规则，按真实页面替换名称、根节点、子选择器和布局。默认打开网址不明确时，先向脚本作者确认，不要从 @match 猜测。交付前检查四个必填字段，确保安装者无需手填网址。不要保留示例网址或占位选择器。"))

        ```javascript
        \(UserScript.cardTemplate.source)
        ```

        \(L("交付格式"))
        \(L("用一个 javascript 代码块给出完整脚本，包含元数据头和全部样式。代码块内只放可直接运行的源码。代码块外附上简短验证步骤。"))
        \(checks)
        """
    }

    func copy(to board: NSPasteboard = .general) -> Bool {
        board.clearContents()
        return board.setString(prompt, forType: .string)
    }
}

private struct CardAdaptationGuide: View {
    @State private var guideCopied = false
    var body: some View {
        let guide = ScriptGenerationGuide.shared
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("卡片适配指南"), systemImage: "rectangle.inset.filled")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    guideCopied = guide.copy()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { guideCopied = false }
                } label: {
                    Label(guideCopied ? L("已复制") : L("复制给 AI"), systemImage: guideCopied ? "checkmark" : "doc.on.doc")
                }
                .controlSize(.small)
                .help(L("复制设计要求、注入规则和内置开发模板，不含当前网址或自定义脚本"))
            }
            Text(L("将提示词发给 AI，补充目标网址、最想看的信息和常用操作，再把生成的脚本粘贴到工具卡中。"))
                .font(.callout).foregroundStyle(.secondary)
            DisclosureGroup(L("查看布局、脚本与验收要求")) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                    Text(guide.content)
                    Text(guide.scenarios)
                    Text(guide.visual + guide.glass + guide.actions)
                    Text(LocalizedStringKey(L("**浅色配色**　%1$@%2$@", guide.theme, guide.colors)))
                    Text(LocalizedStringKey(L("**背景适配**　%1$@", guide.layers)))
                    Text(LocalizedStringKey(L("**尺寸与布局**　%1$@", guide.limits)))
                    Text(LocalizedStringKey(L("**脚本范围**　%1$@", guide.scope)))
                    Text(LocalizedStringKey(L("**链接跳转**　%1$@", guide.links)))
                    Text(LocalizedStringKey(L("**交互与滚动**　%1$@", guide.behavior)))
                    Text(LocalizedStringKey(L("**验收检查**　%1$@", guide.checks)))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 5).padding(.trailing, 10).textSelection(.enabled)
                }.frame(height: 195)
            }
            .font(.callout)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary))
    }
}
