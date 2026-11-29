import Foundation
import os
import Security

nonisolated enum KeychainError: Error, Equatable {
    case unexpectedStatus(OSStatus)
}

/// Generic-password записи одного сервиса; доступны только после первой разблокировки устройства.
actor KeychainStore {
    private let service: String

    init(service: String = Bundle.main.bundleIdentifier ?? "Slog") {
        self.service = service
    }

    func get(_ key: String) throws -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        case errSecItemNotFound:
            return nil
        default:
            Logger.storage.error("Keychain get failed: \(status)")
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func set(_ value: String, for key: String) throws {
        let data = Data(value.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(baseQuery(key) as CFDictionary, attributes as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            let addQuery = baseQuery(key).merging(attributes) { _, new in new }
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                Logger.storage.error("Keychain add failed: \(addStatus)")
                throw KeychainError.unexpectedStatus(addStatus)
            }
        default:
            Logger.storage.error("Keychain update failed: \(updateStatus)")
            throw KeychainError.unexpectedStatus(updateStatus)
        }
    }

    func delete(_ key: String) throws {
        let status = SecItemDelete(baseQuery(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            Logger.storage.error("Keychain delete failed: \(status)")
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}
