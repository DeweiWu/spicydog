import AppKit
import WebKit

@main
struct PanelPerformance {
    @MainActor static func main() {
        _ = NSApplication.shared
        var tool = WebTool()
        tool.address = "https://example.com/tasks"
        tool.scripts = [.cardTemplate]
        tool.refreshOnOpen = false
        let session = WebSession(tool: tool)
        let sessions = [tool.id: session]
        let frame = NSRect(x: -3000, y: 0, width: 400, height: 480)
        let panel = NSPanel(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let content = PanelContent(frame: frame)
        panel.contentView = content
        content.requestSession = { sessions[$0] }
        session.onStatusChange = { [weak content] in content?.updateStatus(for: tool.id) }
        func cycle() {
            content.present([tool], sessions: sessions, transparency: 0.5)
            content.beginEntrance(fast: false)
            panel.orderFrontRegardless()
            content.refreshViewport()
        }
        func drain(_ seconds: Double) {
            // A bare RunLoop leaves AppKit window events queued across iterations.
            let until = Date(timeIntervalSinceNow: seconds)
            repeat {
                autoreleasepool {
                    if let event = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) {
                        NSApp.sendEvent(event)
                    }
                    NSApp.updateWindows()
                }
            } while until.timeIntervalSinceNow > 0
        }
        cycle()
        for _ in 0..<4 {
            let start = CACurrentMediaTime()
            let revision = session.documentRevision
            session.view.loadHTMLString("<main data-inbox>Local test</main>", baseURL: tool.url)
            while session.documentRevision == revision || session.isPreparing {
                autoreleasepool { drain(0.005) }
                precondition(CACurrentMediaTime() - start < 6)
            }
            print("Local adapter ms", Int((CACurrentMediaTime() - start) * 1000))
        }
        drain(0.6)
        for batch in 0..<15 {
            var elapsed = 0.0
            for _ in 0..<100 {
                autoreleasepool {
                    panel.orderOut(nil)
                    content.cancelEntrance()
                    let start = CACurrentMediaTime()
                    cycle()
                    elapsed += CACurrentMediaTime() - start
                    CATransaction.flush()
                }
                autoreleasepool { drain(0.005) }
            }
            drain(0.6)
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            precondition(result == KERN_SUCCESS && session.documentRevision == 4)
            print((batch+1)*100, "opens, mean synchronous ms", elapsed*10, "RSS KiB", info.resident_size/1024)
        }
        guard CommandLine.arguments.count > 1 else { return }
        var live = WebTool()
        live.address = "http://127.0.0.1:\(CommandLine.arguments[1])/tasks"
        live.scripts = [UserScript(source: UserScript.cardTemplate.source
            .replacingOccurrences(of: "https://example.com/tasks", with: live.address))]
        let page = WebSession(tool: live)
        content.requestSession = { _ in
            page.refreshForPresentation(entryURL: live.url!, firstOpen: page.documentRevision == 0, refreshOnOpen: true)
            return page
        }
        page.onStatusChange = { [weak content] in content?.updateStatus(for: live.id) }
        for n in 1...4 {
            let start = CACurrentMediaTime()
            content.present([live], sessions: [live.id: page], transparency: 0.5)
            while page.isPreparing && CACurrentMediaTime() - start < 5 { drain(0.005) }
            precondition(page.error == nil && !page.isPreparing && page.view.isLoading && page.view.alphaValue == 1)
            print("Auto refresh", n, "revealed before slow image, ms", Int((CACurrentMediaTime()-start)*1000))
            content.present([live], sessions: [live.id: page], transparency: 0.5)
            precondition(!page.isPreparing)
            while page.documentRevision < n && CACurrentMediaTime() - start < 5 { drain(0.01) }
            precondition(page.documentRevision == n)
        }
    }
}
