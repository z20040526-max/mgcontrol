import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct SaicAuthenticationConfiguration: Sendable {
    var baseURL = URL(string: "https://capi-pv.saicmotor.com")!
    var brandCode = 2
    var appVersion = "3"
    var appType = "MG"
    var platformType = "ios"
    var mobileType = "iPhone"
    var mobileBrand = "Apple"
    var phoneName: String
    var osVersion: String
    var staticHeaders: [String: String] = [
        "app-type": "mgapp",
        "brandcode": "2",
        "channelID": "MG",
        "os": "iOS",
        "versionCode": "2.3.0",
        "Model": "ehs"
    ]
}

enum SaicAuthenticationError: LocalizedError {
    case loginRejected(String)
    case codeNotSent
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .loginRejected(let message):
            return message
        case .codeNotSent:
            return "验证码发送失败，请完成安全验证后重试"
        case .invalidResponse:
            return "登录服务返回了不完整的数据"
        }
    }
}

struct SaicAuthenticationBackend: AuthenticationBackend {
    let configuration: SaicAuthenticationConfiguration
    let transport: HTTPTransport
    let signer: RequestSigning
    let keychain: KeychainStore
    let clock: MGClock

    init(
        configuration: SaicAuthenticationConfiguration,
        transport: HTTPTransport = URLSessionTransport(),
        signer: RequestSigning,
        keychain: KeychainStore = KeychainStore(),
        clock: MGClock = SystemMGClock()
    ) {
        self.configuration = configuration
        self.transport = transport
        self.signer = signer
        self.keychain = keychain
        self.clock = clock
    }

    func requestCode(phone: String, captcha: CaptchaValidation) async throws {
        let payload = CodeRequest(
            NECaptchaValidate: captcha.validate,
            brandCode: configuration.brandCode,
            mobilePhone: phone,
            captchaId: captcha.captchaID
        )
        let data = try await postForm(path: "/app-mp/uais/1.1/graphicVerificationV2", payload: payload)
        let response = try JSONDecoder().decode(SaicResponse<CodeResponse>.self, from: data)
        guard response.data?.send == "true" else { throw SaicAuthenticationError.codeNotSent }
    }

    func login(phone: String, code: String) async throws -> AuthSession {
        let deviceID = try deviceIdentifier()
        let payload = LoginRequest(
            uuid: deviceID,
            mobile_type: configuration.mobileType,
            phone: phone,
            mobile_brand: configuration.mobileBrand,
            app_version: configuration.appVersion,
            deviceId: deviceID.replacingOccurrences(of: "-", with: ""),
            phoneName: configuration.phoneName,
            vcode: code,
            appType: configuration.appType,
            sid: "",
            platformType: configuration.platformType,
            brandCode: configuration.brandCode,
            os_version: configuration.osVersion
        )
        let data = try await postForm(path: "/app-mp/uais/1.0/quickLoginByVcodeV2", payload: payload)
        let response = try JSONDecoder().decode(SaicResponse<LoginResponse>.self, from: data)
        guard response.data?.loginResult == true, let login = response.data?.loginData else {
            let code = response.data?.mv_code ?? "未知错误"
            throw SaicAuthenticationError.loginRejected("登录失败：\(code)")
        }
        return try await exchange(portalToken: login.token, portalExpiresAt: date(fromMilliseconds: login.expiry_time))
    }

    func refresh(session: AuthSession) async throws -> AuthSession {
        guard let portalToken = session.portalToken else { throw AuthenticationError.sessionExpired }
        if let expiry = session.portalExpiresAt, expiry <= clock.now() {
            throw AuthenticationError.sessionExpired
        }
        return try await exchange(portalToken: portalToken, portalExpiresAt: session.portalExpiresAt)
    }

    func logout(session: AuthSession) async throws {
        // No remote logout endpoint was present in the supplied captures.
    }

    private func exchange(portalToken: String, portalExpiresAt: Date?) async throws -> AuthSession {
        let payload = ExchangeRequest(
            deviceId: try deviceIdentifier(),
            brandCode: String(configuration.brandCode),
            types: [1, 2],
            token: portalToken
        )
        let data = try await get(path: "/app-mp/user/1.1/getOutSideServiceToken", payload: payload)
        let response = try JSONDecoder().decode(SaicResponse<ExchangeResponse>.self, from: data)
        guard let exchange = response.data else { throw SaicAuthenticationError.invalidResponse }
        return AuthSession(
            token: exchange.zoneAccessToken,
            refreshToken: exchange.zoneRefreshToken,
            expiresAt: nil,
            userID: String(exchange.zoneUserId),
            portalToken: portalToken,
            portalExpiresAt: portalExpiresAt
        )
    }

    private func postForm<Payload: Encodable>(path: String, payload: Payload) async throws -> Data {
        let json = try JSONEncoder().encode(payload)
        let body = try formEncodedJSON(json)
        return try await perform(path: path, method: "POST", queryData: nil, body: body)
    }

    private func get<Payload: Encodable>(path: String, payload: Payload) async throws -> Data {
        let json = try JSONEncoder().encode(payload)
        return try await perform(path: path, method: "GET", queryData: json, body: nil)
    }

    private func perform(path: String, method: String, queryData: Data?, body: Data?) async throws -> Data {
        guard var components = URLComponents(url: configuration.baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw APIClientError.invalidBaseURL
        }
        if let queryData {
            components.queryItems = [URLQueryItem(name: "data", value: String(data: queryData, encoding: .utf8))]
        }
        guard let url = components.url, url.scheme?.lowercased() == "https" else {
            throw APIClientError.insecureConnection
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.httpBody = body

        let deviceID = try deviceIdentifier()
        var headers = configuration.staticHeaders
        headers["Accept"] = "application/json"
        headers["Uuid"] = deviceID
        headers["X-client-id"] = deviceID
        let timestamp = String(Int(clock.now().timeIntervalSince1970 * 1_000))
        headers["timestamp"] = timestamp
        if body != nil {
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        }
        let signed = try await signer.sign(
            SigningInput(
                method: method,
                url: url,
                headers: headers,
                body: body,
                timestamp: timestamp,
                nonce: UUID().uuidString.lowercased()
            )
        )
        headers.merge(signed) { _, new in new }
        request.allHTTPHeaderFields = headers

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.perform(request)
        } catch {
            throw APIClientError.transport
        }
        if response.statusCode == 401 { throw AuthenticationError.sessionExpired }
        guard (200...299).contains(response.statusCode) else {
            throw APIClientError.httpStatus(response.statusCode)
        }
        return data
    }

    private func formEncodedJSON(_ json: Data) throws -> Data {
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "data", value: String(data: json, encoding: .utf8))]
        guard let body = components.percentEncodedQuery?.data(using: .utf8) else {
            throw SaicAuthenticationError.invalidResponse
        }
        return body
    }

    private func deviceIdentifier() throws -> String {
        let key = "saic-device-id"
        if let value = try keychain.string(for: key) { return value }
        let value = UUID().uuidString.lowercased()
        try keychain.save(value, for: key)
        return value
    }

    private func date(fromMilliseconds value: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(value) / 1_000)
    }
}

private struct SaicResponse<Value: Decodable>: Decodable {
    let data: Value?
}

private struct CodeRequest: Encodable {
    let NECaptchaValidate: String
    let brandCode: Int
    let mobilePhone: String
    let captchaId: String
}

private struct CodeResponse: Decodable {
    let send: String
}

private struct LoginRequest: Encodable {
    let uuid: String
    let mobile_type: String
    let phone: String
    let mobile_brand: String
    let app_version: String
    let deviceId: String
    let phoneName: String
    let vcode: String
    let appType: String
    let sid: String
    let platformType: String
    let brandCode: Int
    let os_version: String
}

private struct LoginResponse: Decodable {
    let loginResult: Bool
    let loginData: LoginData?
    let mv_code: String?
}

private struct LoginData: Decodable {
    let token: String
    let expiry_time: Int
}

private struct ExchangeRequest: Encodable {
    let deviceId: String
    let brandCode: String
    let types: [Int]
    let token: String
}

private struct ExchangeResponse: Decodable {
    let zoneUserId: Int
    let zoneAccessToken: String
    let zoneRefreshToken: String?
}
