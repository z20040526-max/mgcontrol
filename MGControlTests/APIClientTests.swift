import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import MGControl

final class APIClientTests: XCTestCase {
    func testRead401RefreshesAndReplaysWithRefreshedSession() async throws {
        let transport = RecordingTransport(responses: [
            (401, #"{"error":"fictional-unauthorized"}"#),
            (200, #"{"ok":true}"#)
        ])
        let backend = AuthBackendStub(initialToken: "initial-fictional-token")
        let fixture = try await makeClient(transport: transport, backend: backend)
        defer { try? fixture.keychain.removeValue(for: "auth-session") }

        let data = try await fixture.client.data(method: "GET", path: "/fictional/status")

        XCTAssertEqual(data, Data(#"{"ok":true}"#.utf8))
        let requestCount = await transport.requestCount()
        let tokens = await transport.requestTokens()
        let refreshCount = await backend.refreshCallCount
        XCTAssertEqual(requestCount, 2)
        XCTAssertEqual(tokens, ["initial-fictional-token", "refreshed-fictional-token"])
        XCTAssertEqual(refreshCount, 1)
    }

    func testRead401AfterRefreshStopsAfterOneReplay() async throws {
        let transport = RecordingTransport(responses: [
            (401, #"{"error":"first-fictional-401"}"#),
            (401, #"{"error":"second-fictional-401"}"#)
        ])
        let backend = AuthBackendStub(initialToken: "initial-fictional-token")
        let fixture = try await makeClient(transport: transport, backend: backend)
        defer { try? fixture.keychain.removeValue(for: "auth-session") }

        await expectThrows({
            try await fixture.client.data(method: "GET", path: "/fictional/status")
        }, verify: { error in
            self.assertHTTPStatus(error, expectedStatus: 401)
        })

        let requestCount = await transport.requestCount()
        let refreshCount = await backend.refreshCallCount
        XCTAssertEqual(requestCount, 2)
        XCTAssertEqual(refreshCount, 1)
    }

    func testControl401IsNotRefreshedOrReplayed() async throws {
        let transport = RecordingTransport(responses: [
            (401, #"{"error":"fictional-control-unauthorized"}"#),
            (200, #"{"ok":true}"#)
        ])
        let backend = AuthBackendStub(initialToken: "initial-fictional-token")
        let fixture = try await makeClient(transport: transport, backend: backend)
        defer { try? fixture.keychain.removeValue(for: "auth-session") }

        await expectThrows({
            try await fixture.client.data(
                method: "POST",
                path: "/fictional/control",
                kind: .control
            )
        }, verify: { error in
            self.assertHTTPStatus(error, expectedStatus: 401)
        })

        let requestCount = await transport.requestCount()
        let tokens = await transport.requestTokens()
        let refreshCount = await backend.refreshCallCount
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(tokens, ["initial-fictional-token"])
        XCTAssertEqual(refreshCount, 0)
    }

    func testHTTPBaseURLIsRejectedBeforeAuthenticationOrTransport() async {
        let transport = RecordingTransport(responses: [])
        let client = APIClient(
            baseURL: URL(string: "http://example.invalid")!,
            transport: transport,
            signer: RequestSignerStub(),
            authService: AuthService(),
            clock: ImmediateTestClock()
        )

        await expectThrows({
            try await client.data(method: "GET", path: "/fictional/status")
        }, verify: { error in
            guard let apiError = error as? APIClientError else {
                XCTFail("预期 APIClientError.insecureConnection，实际为 \(error)")
                return
            }
            guard case .insecureConnection = apiError else {
                XCTFail("预期 APIClientError.insecureConnection，实际为 \(apiError)")
                return
            }
        })

        let requestCount = await transport.requestCount()
        XCTAssertEqual(requestCount, 0)
    }

    func testHTTPStatusErrorOmitsResponseBodyAndRequestSecrets() async throws {
        let responseSecret = "fictional-response-body-secret"
        let requestSecret = "fictional-request-token-secret"
        let transport = RecordingTransport(responses: [
            (500, #"{"private":"\#(responseSecret)"}"#)
        ])
        let backend = AuthBackendStub(initialToken: requestSecret)
        let fixture = try await makeClient(transport: transport, backend: backend)
        defer { try? fixture.keychain.removeValue(for: "auth-session") }

        await expectThrows({
            try await fixture.client.data(method: "GET", path: "/fictional/status")
        }, verify: { error in
            self.assertHTTPStatus(error, expectedStatus: 500)
            let renderedError = [
                String(describing: error),
                String(reflecting: error),
                error.localizedDescription
            ].joined(separator: "\n")
            XCTAssertFalse(renderedError.contains(responseSecret))
            XCTAssertFalse(renderedError.contains(requestSecret))
        })

        let requestCount = await transport.requestCount()
        let refreshCount = await backend.refreshCallCount
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(refreshCount, 0)
    }

    private func makeClient(
        transport: RecordingTransport,
        backend: AuthBackendStub
    ) async throws -> (client: APIClient, keychain: KeychainStore) {
        let keychain = KeychainStore(service: "MGControlTests.\(UUID().uuidString)")
        let clock = ImmediateTestClock()
        let authService = AuthService(backend: backend, keychain: keychain, clock: clock)
        _ = try await authService.login(phone: "00000000000", code: "000000")
        let client = APIClient(
            baseURL: URL(string: "https://unit.test")!,
            transport: transport,
            signer: RequestSignerStub(),
            authService: authService,
            staticHeaders: ["x-test": "fictional-header"],
            clock: clock
        )
        return (client, keychain)
    }

    private func assertHTTPStatus(
        _ error: Error,
        expectedStatus: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let apiError = error as? APIClientError else {
            XCTFail("预期 APIClientError.httpStatus，实际为 \(error)", file: file, line: line)
            return
        }
        guard case .httpStatus(let status) = apiError else {
            XCTFail("预期 APIClientError.httpStatus，实际为 \(apiError)", file: file, line: line)
            return
        }
        XCTAssertEqual(status, expectedStatus, file: file, line: line)
    }
}

private struct RequestSignerStub: RequestSigning {
    func sign(_ input: SigningInput) async throws -> [String: String] {
        ["x-sign": "fictional-signature"]
    }
}

private actor AuthBackendStub: AuthenticationBackend {
    private let initialSession: AuthSession
    private let refreshedSession: AuthSession
    private(set) var refreshCallCount = 0

    init(initialToken: String) {
        let expiresAt = ImmediateTestClock().now().addingTimeInterval(3600)
        initialSession = AuthSession(
            token: initialToken,
            refreshToken: "initial-fictional-refresh-token",
            expiresAt: expiresAt,
            userID: "fictional-user",
            portalToken: nil,
            portalExpiresAt: nil
        )
        refreshedSession = AuthSession(
            token: "refreshed-fictional-token",
            refreshToken: "refreshed-fictional-refresh-token",
            expiresAt: expiresAt,
            userID: "fictional-user",
            portalToken: nil,
            portalExpiresAt: nil
        )
    }

    func requestCode(phone: String, captcha: CaptchaValidation) async throws {}

    func login(phone: String, code: String) async throws -> AuthSession {
        initialSession
    }

    func refresh(session: AuthSession) async throws -> AuthSession {
        refreshCallCount += 1
        return refreshedSession
    }

    func logout(session: AuthSession) async throws {}
}

private actor RecordingTransport: HTTPTransport {
    private struct Response {
        let statusCode: Int
        let body: Data
    }

    private var responses: [Response]
    private var requests: [URLRequest] = []

    init(responses: [(statusCode: Int, body: String)]) {
        self.responses = responses.map {
            Response(statusCode: $0.statusCode, body: Data($0.body.utf8))
        }
    }

    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !responses.isEmpty else { throw TransportStubError.noResponse }
        let response = responses.removeFirst()
        let httpResponse = HTTPURLResponse(
            url: request.url ?? URL(string: "https://unit.test")!,
            statusCode: response.statusCode,
            httpVersion: nil,
            headerFields: nil
        )!
        return (response.body, httpResponse)
    }

    func requestCount() -> Int {
        requests.count
    }

    func requestTokens() -> [String] {
        requests.map { $0.value(forHTTPHeaderField: "x-token") ?? "" }
    }
}

private enum TransportStubError: Error {
    case noResponse
}
