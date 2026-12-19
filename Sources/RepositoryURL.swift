import Foundation
import Darwin

enum RepositoryURL {
    typealias Approval = @MainActor @Sendable (URL, URL) -> Bool

    static func normalized(_ input: String) -> String {
        guard var parts = URLComponents(string: input), parts.scheme == "https",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil else { return input }
        var path = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard path.count >= 6, path.allSatisfy({ ![".", ".."].contains($0.removingPercentEncoding ?? "") }),
              parts.percentEncodedPath.hasSuffix(".user.js") || parts.percentEncodedPath.hasSuffix(".json") else { return input }
        switch parts.host?.lowercased() {
        case "github.com":
            guard ["blob", "raw"].contains(path[3]), !path[1].isEmpty, !path[2].isEmpty else { return input }
            parts.host = "raw.githubusercontent.com"
            path.remove(at: 3)
        case "gitlab.com":
            guard let marker = path.firstIndex(of: "-"), marker >= 3, marker + 3 < path.count,
                  ["blob","raw"].contains(path[marker + 1]) else { return input }
            path[marker + 1] = "raw"
        default: return input
        }
        parts.fragment = nil
        parts.percentEncodedPath = path.joined(separator: "/")
        return parts.string ?? input
    }


    static func validate(_ url: URL) throws {
        guard url.scheme == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
            throw Catalog.Failure(message: L("请使用不含凭据、参数或片段的 HTTPS 地址。"))
        }
    }

    static func check(from: URL, to: URL, hops: Int, approve: Approval?) async throws {
        guard hops < 5 else { throw Catalog.Failure(message: L("下载跳转超过 5 次，请使用最终文件地址。")) }
        try validate(to)
        let source = from.host?.lowercased(), target = to.host!.lowercased()
        if source == target && (from.port ?? 443) == (to.port ?? 443) { return }
        if source != target {
            guard publicHost(target) else {
                throw Catalog.Failure(message: L("已阻止跳转到内网或无法解析的主机。内网仓库请直接填写最终地址。"))
            }
            if source == "github.com", target == "raw.githubusercontent.com",
               (from.port ?? 443) == 443, (to.port ?? 443) == 443 { return }
        }
        try Task.checkCancellation()
        guard let approve, await approve(from, to) else {
            throw Catalog.Failure(message: L("未授权跨站下载，请手动预览并确认来源。"))
        }
    }

    // Check every answer, including IPv4-mapped IPv6 addresses.
    static func publicHost(_ host: String) -> Bool {
        var first: UnsafeMutablePointer<addrinfo>?
        let name = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        guard getaddrinfo(name, nil, nil, &first) == 0, let first else { return false }
        defer { freeaddrinfo(first) }
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let entry = cursor?.pointee {
            cursor = entry.ai_next
            guard let address = entry.ai_addr else { return false }
            var bytes: [UInt8]
            switch entry.ai_family {
            case AF_INET:
                var ip = UnsafeRawPointer(address).load(as: sockaddr_in.self).sin_addr
                bytes = withUnsafeBytes(of: &ip) { Array($0) }
            case AF_INET6:
                var ip = UnsafeRawPointer(address).load(as: sockaddr_in6.self).sin6_addr
                bytes = withUnsafeBytes(of: &ip) { Array($0) }
                if bytes.prefix(10).allSatisfy({ $0 == 0 }), bytes[10] == 255, bytes[11] == 255 {
                    bytes = Array(bytes.suffix(4))
                } else {
                    guard bytes[0] & 0xe0 == 0x20, !bytes.starts(with: [0x20,0x02]),
                          !bytes.starts(with: [0x20,0x01,0,0]) else { return false }
                    continue
                }
            default: return false
            }
            let a = bytes[0], b = bytes[1]
            if [0,10,127].contains(a) || a >= 224 || (a == 169 && b == 254) ||
                (a == 172 && (16...31).contains(b)) || (a == 192 && b == 168) ||
                (a == 100 && (64...127).contains(b)) || (a == 198 && (18...19).contains(b)) { return false }
        }
        return true
    }
}
