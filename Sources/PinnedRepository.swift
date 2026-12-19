import Foundation
import Network
import Security
import CryptoKit

// Only for a user-confirmed repository whose TLS handshake failed in URLSession.
// One HTTPS GET per connection, no redirects, credentials or cookies.
final class PinnedRepository: @unchecked Sendable {
    private let queue = DispatchQueue(label: "SpicyDog.repository.https")
    private var connection: NWConnection?
    private var continuation: CheckedContinuation<Data, Error>?
    private var buffer = Data()
    private var verified = false
    private var limit = 0
    private typealias Failure = Catalog.Failure

    static func fetch(_ url: URL, limit: Int) async throws -> Data {
        let request = PinnedRepository()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                request.queue.async {
                    request.continuation = continuation
                    request.start(url, limit)
                }
                if Task.isCancelled { request.cancel() }
            }
        } onCancel: { request.cancel() }
    }

    private func cancel() {
        queue.async { self.finish(.failure(CancellationError())) }
    }

    private func finish(_ result: Result<Data, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        connection?.cancel()
        connection = nil
        continuation.resume(with: result)
    }

    private func start(_ url: URL, _ limit: Int) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, let host = url.host?.lowercased(),
              host.range(of: #"^[a-z0-9.\-]+\z"#, options: .regularExpression) != nil,
              let port = UInt16(exactly: url.port ?? 443), port > 0 else {
            finish(.failure(URLError(.badURL))); return
        }
        let endpoint = host + ":" + String(port)
        let key = "RepoPin." + endpoint
        guard let expected = UserDefaults.standard.string(forKey: key) else {
            finish(.failure(URLError(.serverCertificateUntrusted))); return
        }
        self.limit = limit
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_verify_block(options, { [weak self] _, trust, complete in
            guard let self, self.continuation != nil,
                  let chain = SecTrustCopyCertificateChain(sec_trust_copy_ref(trust).takeRetainedValue()) as? [SecCertificate],
                  let leaf = chain.first else { complete(false); return }
            let actual = RepositoryTrust.fingerprint(leaf)
            guard actual == expected, UserDefaults.standard.string(forKey: key) == expected else {
                complete(false)
                self.finish(.failure(RepositoryTrust(endpoint: endpoint, digest: actual, previous: expected)))
                return
            }
            self.verified = true
            complete(true)
        }, queue)
        let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!,
                                using: NWParameters(tls: tls, tcp: NWProtocolTCP.Options()))
        connection = conn
        let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        let message = "GET \(path) HTTP/1.0\r\nHost: \(endpoint)\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n"
        conn.stateUpdateHandler = { [weak self] state in
            guard let self, let connection = self.connection else { return }
            switch state {
            case .ready:
                guard self.verified else { self.finish(.failure(URLError(.serverCertificateUntrusted))); return }
                connection.send(content: Data(message.utf8), completion: .contentProcessed { [weak self] error in
                    if let error { self?.finish(.failure(error)) }
                    else { self?.receive() }
                })
            case .failed(let error): self.finish(.failure(error))
            default: break
            }
        }
        queue.asyncAfter(deadline: .now() + 20) { [weak self] in self?.finish(.failure(URLError(.timedOut))) }
        conn.start(queue: queue)
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 32768) { [weak self] data, _, done, error in
            guard let self else { return }
            if let error { self.finish(.failure(error)); return }
            if let data { self.buffer.append(data) }
            if self.buffer.count > self.limit + 32768 {
                self.finish(.failure(Failure(message: L("仓库响应超过大小限制。"))))
            } else if done {
                self.finish(Result { try Self.body(self.buffer, limit: self.limit) })
            } else { self.receive() }
        }
    }

    static func body(_ data: Data, limit: Int) throws -> Data {
        guard let split = data.range(of: Data("\r\n\r\n".utf8)), split.lowerBound <= 32768,
              let header = String(data: data[..<split.lowerBound], encoding: .isoLatin1) else {
            throw URLError(.badServerResponse)
        }
        let lines = header.components(separatedBy: "\r\n")
        let status = lines[0].split(separator: " ")
        guard status.count >= 2, ["HTTP/1.0","HTTP/1.1"].contains(status[0]), status[1] == "200" else {
            throw Failure(message: L("仓库未返回文件，请检查路径和访问权限。"))
        }
        let payload = data[split.upperBound...]
        var length: Int?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { throw URLError(.badServerResponse) }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces).lowercased()
            switch line[..<colon].lowercased() {
            case "content-length":
                guard length == nil, let size = Int(value) else { throw URLError(.badServerResponse) }
                length = size
            case "transfer-encoding": throw URLError(.cannotDecodeContentData)
            case "content-encoding" where value != "identity": throw URLError(.cannotDecodeContentData)
            case "content-type" where value.hasPrefix("text/html"): throw URLError(.badServerResponse)
            default: break
            }
        }
        guard payload.count <= limit, length == payload.count else {
            throw Failure(message: L("请确认静态文件大小未超限，并由服务器返回正确的 Content-Length。"))
        }
        return Data(payload)
    }
}
