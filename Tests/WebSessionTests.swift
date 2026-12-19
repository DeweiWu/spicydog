@main
struct WebSessionTests {
    static func main() {
        typealias Action = WebSession.PresentationAction
        for enabled in [true, false] {
            for reusable in [true, false] {
                precondition(Action.decide(firstOpen: true, refreshOnOpen: enabled,
                                           preparing: false, canReload: reusable) == .openEntry)
                precondition(Action.decide(firstOpen: false, refreshOnOpen: enabled,
                                           preparing: true, canReload: reusable) == .keep)
                let expected: Action = enabled ? (reusable ? .reload : .openEntry) : .keep
                precondition(Action.decide(firstOpen: false, refreshOnOpen: enabled,
                                           preparing: false, canReload: reusable) == expected)
            }
        }
        print("WebSession checks passed")
    }
}
