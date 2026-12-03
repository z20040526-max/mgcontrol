import Foundation

struct AuthSession: Codable, Sendable {
    let token: String
    let refreshToken: String?
    let expiresAt: Date?
    let userID: String?
    let portalToken: String?
    let portalExpiresAt: Date?
}

struct CaptchaValidation: Sendable {
    let captchaID: String
    let validate: String
}

protocol AuthenticationBackend: Sendable {
    func requestCode(phone: String, captcha: CaptchaValidation) async throws
    func login(phone: String, code: String) async throws -> AuthSession
    func refresh(session: AuthSession) async throws -> AuthSession
    func logout(session: AuthSession) async throws
}

enum AuthenticationError: LocalizedError {
    case configurationMissing
    case signInRequired
    case sessionExpired

    var errorDescription: String? {
        switch self {
        case .configurationMissing:
            return "请提供本人账号的登录/刷新抓包后配置真实登录流程"
        case .signInRequired:
            return "请先登录本人账号"
        case .sessionExpired:
            return "登录已失效，请重新登录"
        }
    }
}

struct UnavailableAuthenticationBackend: AuthenticationBackend {
    func requestCode(phone: String, captcha: CaptchaValidation) async throws {
        throw AuthenticationError.configurationMissing
    }
    func login(phone: String, code: String) async throws -> AuthSession {
        throw AuthenticationError.configurationMissing
    }
    func refresh(session: AuthSession) async throws -> AuthSession {
        throw AuthenticationError.configurationMissing
    }
    func logout(session: AuthSession) async throws {}
}

actor AuthService {
    private static let storageKey = "auth-session"

    private let backend: AuthenticationBackend
    private let keychain: KeychainStore
    private let clock: MGClock
    private var session: AuthSession?
    private var didRestore = false
    private var refreshTask: Task<AuthSession, Error>?
    private var generation = 0

    init(
        backend: AuthenticationBackend = UnavailableAuthenticationBackend(),
        keychain: KeychainStore = KeychainStore(),
        clock: MGClock = SystemMGClock()
    ) {
        self.backend = backend
        self.keychain = keychain
        self.clock = clock
    }

    func requestCode(phone: String, captcha: CaptchaValidation) async throws {
        try await backend.requestCode(phone: phone, captcha: captcha)
    }

    func login(phone: String, code: String) async throws -> AuthSession {
        generation += 1
        refreshTask?.cancel()
        refreshTask = nil
        let authenticated = try await backend.login(phone: phone, code: code)
        try persist(authenticated)
        session = authenticated
        didRestore = true
        return authenticated
    }

    func validSession() async throws -> AuthSession {
        try restoreIfNeeded()
        guard let session else { throw AuthenticationError.signInRequired }

        if let expiresAt = session.expiresAt,
           expiresAt.timeIntervalSince(clock.now()) > 60 {
            return session
        }
        if session.expiresAt == nil { return session }
        return try await refresh(session: session)
    }

    func refreshSession() async throws -> AuthSession {
        try restoreIfNeeded()
        guard let session else { throw AuthenticationError.signInRequired }
        return try await refresh(session: session)
    }

    func logout() async {
        generation += 1
        try? restoreIfNeeded()
        let oldSession = session
        session = nil
        didRestore = true
        refreshTask?.cancel()
        refreshTask = nil
        try? keychain.removeValue(for: Self.storageKey)
        if let oldSession {
            try? await backend.logout(session: oldSession)
        }
    }

    private func refresh(session oldSession: AuthSession) async throws -> AuthSession {
        if let refreshTask { return try await refreshTask.value }

        let startingGeneration = generation
        let task = Task { try await backend.refresh(session: oldSession) }
        refreshTask = task
        defer { refreshTask = nil }

        do {
            let refreshed = try await task.value
            guard startingGeneration == generation else { throw AuthenticationError.sessionExpired }
            try persist(refreshed)
            session = refreshed
            return refreshed
        } catch {
            if !Task.isCancelled, startingGeneration == generation {
                session = nil
                try? keychain.removeValue(for: Self.storageKey)
            }
            throw error
        }
    }

    private func restoreIfNeeded() throws {
        guard !didRestore else { return }
        didRestore = true
        guard let data = try keychain.data(for: Self.storageKey) else { return }
        session = try JSONDecoder().decode(AuthSession.self, from: data)
    }

    private func persist(_ session: AuthSession) throws {
        let data = try JSONEncoder().encode(session)
        try keychain.save(data, for: Self.storageKey)
    }
}
