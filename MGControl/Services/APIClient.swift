import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

protocol HTTPTransport: Sendable {
    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

struct URLSessionTransport: HTTPTransport {
    let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw APIClientError.invalidResponse
        }
        return (data, response)
    }
}

enum APIClientError: LocalizedError {
    case invalidBaseURL
    case insecureConnection
    case invalidResponse
    case transport
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            return "车辆服务地址无效"
        case .insecureConnection:
            return "车辆服务必须使用 HTTPS"
        case .invalidResponse:
            return "车辆服务返回了无法识别的响应"
        case .transport:
            return "网络连接失败，无法确认请求是否送达"
        case .httpStatus(let status):
            return "车辆服务请求失败（HTTP \(status)）"
        }
    }
}

struct APIClient: Sendable {
    enum RequestKind: Sendable {
        case read
        case control
    }

    let baseURL: URL
    let transport: HTTPTransport
    let signer: RequestSigning
    let authService: AuthService
    let staticHeaders: [String: String]
    let clock: MGClock

    init(
        baseURL: URL,
        transport: HTTPTransport = URLSessionTransport(),
        signer: RequestSigning,
        authService: AuthService,
        staticHeaders: [String: String] = [:],
        clock: MGClock = SystemMGClock()
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.signer = signer
        self.authService = authService
        self.staticHeaders = staticHeaders
        self.clock = clock
    }

    func data<Body: Encodable>(
        method: String,
        path: String,
        query: [String: String] = [:],
        body: Body?,
        kind: RequestKind = .read
    ) async throws -> Data {
        guard baseURL.scheme?.lowercased() == "https" else {
            throw APIClientError.insecureConnection
        }

        let session = try await authService.validSession()
        do {
            return try await perform(
                method: method,
                path: path,
                query: query,
                body: body,
                token: session.token
            )
        } catch APIClientError.httpStatus(401) where kind == .read {
            let refreshed = try await authService.refreshSession()
            return try await perform(
                method: method,
                path: path,
                query: query,
                body: body,
                token: refreshed.token
            )
        } catch {
            throw error
        }
    }

    func data(
        method: String,
        path: String,
        query: [String: String] = [:],
        kind: RequestKind = .read
    ) async throws -> Data {
        try await data(
            method: method,
            path: path,
            query: query,
            body: Optional<EmptyRequestBody>.none,
            kind: kind
        )
    }

    private func perform<Body: Encodable>(
        method: String,
        path: String,
        query: [String: String],
        body: Body?,
        token: String
    ) async throws -> Data {
        let requestURL = try url(path: path, query: query)
        var request = URLRequest(url: requestURL)
        request.httpMethod = method
        request.timeoutInterval = 20

        var headers = staticHeaders
        headers["Accept"] = "application/json"
        headers["x-token"] = token

        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            headers["Content-Type"] = "application/json"
        }

        let timestamp = String(Int(clock.now().timeIntervalSince1970 * 1_000))
        let nonce = makeNonce(timestamp: timestamp)
        let signedHeaders = try await signer.sign(
            SigningInput(
                method: method,
                url: requestURL,
                headers: headers,
                body: request.httpBody,
                timestamp: timestamp,
                nonce: nonce
            )
        )
        headers["x-timestamp"] = timestamp
        headers["x-nonce"] = nonce
        headers.merge(signedHeaders) { _, new in new }
        request.allHTTPHeaderFields = headers

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.perform(request)
        } catch {
            throw APIClientError.transport
        }
        guard (200...299).contains(response.statusCode) else {
            throw APIClientError.httpStatus(response.statusCode)
        }
        return data
    }

    private func makeNonce(timestamp: String) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        return timestamp + String((0..<20).compactMap { _ in alphabet.randomElement() })
    }

    private func url(path: String, query: [String: String]) throws -> URL {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        ) else {
            throw APIClientError.invalidBaseURL
        }
        if !query.isEmpty {
            components.queryItems = query
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url, url.scheme?.lowercased() == "https" else {
            throw APIClientError.invalidBaseURL
        }
        return url
    }
}

private struct EmptyRequestBody: Encodable {}
