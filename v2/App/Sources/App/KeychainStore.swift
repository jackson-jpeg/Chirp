import ChirpCore
import Foundation
import Security

/// ChirpCore's `KeyStore` in the Keychain: this phone's identity keys, kept on
/// this device only and readable after the first unlock.
struct KeychainStore: KeyStore {
    let service = "com.jacksonmsanger.chirpchirp.identity"

    func load(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    func delete(_ account: String) {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(match as CFDictionary)
    }

    #if DEBUG
    /// Test builds, launched with `-freshStart`: forget everything Chirp kept on this phone, its own Keychain
    /// entries and its settings. Deleting the app leaves the Keychain, and the shared simulators are everybody's,
    /// so a run clears its own traces this way. Called before anything is read.
    static func freshStartIfAsked(_ args: [String] = ProcessInfo.processInfo.arguments) {
        guard args.contains("-freshStart") else { return }
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: KeychainStore().service] as CFDictionary)
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
    }

    /// `-KeptReport <file>`: what this launch found kept, for the test that checks a clean start.
    static func reportKept() {
        guard let path = UserDefaults.standard.string(forKey: "KeptReport") else { return }
        let name = UserDefaults.standard.dictionary(forKey: "you")?["name"] as? String ?? ""
        let store = BirdhouseStore()
        try? "name=\(name) birdhouse=\(store.load()?.name ?? "") others=\(store.loadOthers().count) back=\(store.loadWayBack()?.name ?? "")"
            .write(toFile: path, atomically: true, encoding: .utf8)
    }
    #endif

    func save(_ data: Data, account: String) throws {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(match as CFDictionary)
        var add = match
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}
