import CoreFoundation
import Foundation
import Security

struct KeychainStore: Sendable {
    enum KeychainError: LocalizedError {
        case encodingFailed
        case unexpectedStatus(OSStatus)

        var errorDescription: String? {
            switch self {
            case .encodingFailed:
                return "无法安全保存凭据"
            case .unexpectedStatus(let status):
                return "钥匙串操作失败（\(status)）"
            }
        }
    }

    let service: String

    init(service: String = "personal.mgcontrol.credentials") {
        self.service = service
    }

    func save(_ value: String, for key: String) throws {
        guard let data = value.data(using: .utf8) else { throw KeychainError.encodingFailed }
        try save(data, for: key)
    }

    func save(_ data: Data, for key: String) throws {
        let query = baseQuery(for: key)
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            let result = SecItemUpdate(
                query as CFDictionary,
                [kSecAttrValueData as String: data] as CFDictionary
            )
            guard result == errSecSuccess else { throw KeychainError.unexpectedStatus(result) }
            return
        }
        guard status == errSecItemNotFound else { throw KeychainError.unexpectedStatus(status) }

        var item = query
        item[kSecAttrValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let result = SecItemAdd(item as CFDictionary, nil)
        guard result == errSecSuccess else { throw KeychainError.unexpectedStatus(result) }
    }

    func string(for key: String) throws -> String? {
        guard let data = try data(for: key) else { return nil }
        guard let value = String(data: data, encoding: .utf8) else { throw KeychainError.encodingFailed }
        return value
    }

    func data(for key: String) throws -> Data? {
        var query = baseQuery(for: key)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
        return result as? Data
    }

    func removeValue(for key: String) throws {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}

struct PersonalOnlineConfiguration: Codable, Sendable {
    var baseURL = URL(string: "https://app-vc.z-onesoft.com")!
    var staticHeaders: [String: String] = [:]
    var lockCommandValue: Int?
    var unlockCommandValue: Int?
    var sentryEnableActionValue: Int?
    var sentryDisableActionValue: Int?

    var hasVerifiedLockDirections: Bool {
        lockCommandValue != nil && unlockCommandValue != nil
    }

    var hasVerifiedSentryActions: Bool {
        sentryEnableActionValue != nil && sentryDisableActionValue != nil
    }

    static func load(userDefaults: UserDefaults = .standard) throws -> PersonalOnlineConfiguration {
        guard let data = userDefaults.data(forKey: "personal-online-configuration") else {
            return PersonalOnlineConfiguration()
        }
        return try JSONDecoder().decode(PersonalOnlineConfiguration.self, from: data)
    }

    func save(userDefaults: UserDefaults = .standard) throws {
        let data = try JSONEncoder().encode(self)
        userDefaults.set(data, forKey: "personal-online-configuration")
    }
}
