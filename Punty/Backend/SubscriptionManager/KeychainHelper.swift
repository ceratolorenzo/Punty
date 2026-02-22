// KeychainHelper.swift
import Foundation
import Security

final class KeychainHelper {
    static let shared = KeychainHelper()
    private init() {}

    func save(_ value: String, service: String, account: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        let query: [CFString:Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]

        // If item exists, update it
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            let update: [CFString:Any] = [kSecValueData: data]
            let status2 = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            return status2 == errSecSuccess
        } else {
            // Add new
            var add = query
            add[kSecValueData] = data
            let status2 = SecItemAdd(add as CFDictionary, nil)
            return status2 == errSecSuccess
        }
    }

    func read(service: String, account: String) -> String? {
        let query: [CFString:Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data,
              let str = String(data: data, encoding: .utf8) else { return nil }
        return str
    }

    func delete(service: String, account: String) {
        let query: [CFString:Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// IdentityStore helpers
struct IdentityStore {
    static let service = "com.Punty"
    static let deviceAccount = "appDeviceId"
    static let jwtAccount = "authJWT"
    static let serverUserIdAccount = "serverUserId"

    // Notification posted whenever auth state changes (token or server user id saved/cleared)
    static let authDidChangeNotification = Notification.Name("IdentityStore.authDidChange")

    // Keep a stable local UUID for anonymous appAccountToken usage
    static func getOrCreateLocalUserId() -> String {
        if let id = KeychainHelper.shared.read(service: service, account: deviceAccount) {
            return id
        }
        let newId = UUID().uuidString
        let ok = KeychainHelper.shared.save(newId, service: service, account: deviceAccount)
        if !ok { print("⚠️ Failed to persist deviceId to keychain") }
        return newId
    }

    static func saveLocalUserId(_ id: String) {
        let ok = KeychainHelper.shared.save(id, service: service, account: deviceAccount)
        if !ok { print("⚠️ Failed to persist deviceId to keychain (saveLocalUserId)") }
    }

    // Save JWT and post notification if save succeeds
    static func saveAuthJWT(_ jwt: String) {
        let ok = KeychainHelper.shared.save(jwt, service: service, account: jwtAccount)
        if !ok {
            print("⚠️ Failed to save JWT to keychain")
            return
        }
        // Notify listeners that auth changed (token saved)
        NotificationCenter.default.post(name: authDidChangeNotification, object: nil)
    }

    // Convenience: save both jwt and server user id atomically (post single notification)
    static func saveAuth(jwt: String, serverUserId: String?) {
        var savedAny = false
        let jwtOk = KeychainHelper.shared.save(jwt, service: service, account: jwtAccount)
        if jwtOk { savedAny = true } else { print("⚠️ Failed to save JWT to keychain (saveAuth)") }

        if let id = serverUserId {
            let idOk = KeychainHelper.shared.save(id, service: service, account: serverUserIdAccount)
            if idOk { savedAny = true } else { print("⚠️ Failed to save server user id to keychain (saveAuth)") }
        }

        if savedAny {
            NotificationCenter.default.post(name: authDidChangeNotification, object: nil)
        }
    }

    static func getAuthJWT() -> String? {
        return KeychainHelper.shared.read(service: service, account: jwtAccount)
    }

    static func clearAuthJWT() {
        KeychainHelper.shared.delete(service: service, account: jwtAccount)
        // Notify listeners that token was removed
        NotificationCenter.default.post(name: authDidChangeNotification, object: nil)
    }

    static func saveServerUserId(_ id: String) {
        let ok = KeychainHelper.shared.save(id, service: service, account: serverUserIdAccount)
        if !ok {
            print("⚠️ Failed to save server user id to keychain")
            return
        }
        NotificationCenter.default.post(name: authDidChangeNotification, object: nil)
    }

    static func getServerUserId() -> String? {
        return KeychainHelper.shared.read(service: service, account: serverUserIdAccount)
    }

    static func clearServerUserId() {
        KeychainHelper.shared.delete(service: service, account: serverUserIdAccount)
        NotificationCenter.default.post(name: authDidChangeNotification, object: nil)
    }
}
