import Foundation

// Simplified Chinese is the source language. Keep script and user content
// out of the format string so percent signs in arguments remain literal.
func L(_ key: String, _ arguments: Any...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    guard !arguments.isEmpty else { return format }
    return String(format: format, arguments: arguments.map { String(describing: $0) as NSString })
}
