import Foundation

struct SigningInput: Sendable {
    let method: String
    let url: URL
    let headers: [String: String]
    let body: Data?
    let timestamp: String
    let nonce: String
}

protocol RequestSigning: Sendable {
    func sign(_ input: SigningInput) async throws -> [String: String]
}

enum RequestSigningError: LocalizedError {
    case missingImplementation
    case invalidOutput

    var errorDescription: String? {
        switch self {
        case .missingImplementation:
            return "尚未接入可在 iOS 运行的 x-sign 签名实现"
        case .invalidOutput:
            return "签名实现未返回有效结果"
        }
    }
}

struct UnavailableRequestSigner: RequestSigning {
    func sign(_ input: SigningInput) async throws -> [String: String] {
        throw RequestSigningError.missingImplementation
    }
}

protocol MGClock: Sendable {
    func now() -> Date
    func sleep(for interval: Duration) async throws
}

struct SystemMGClock: MGClock {
    func now() -> Date { Date() }

    func sleep(for interval: Duration) async throws {
        try await Task.sleep(for: interval)
    }
}
