import Foundation
import RemoteDomain
import RemoteFeature
import Security

/// The remote key in iCloud Keychain: a synchronizable generic-password item, accessible after
/// first unlock, in the keychain group both apps share.
///
/// Synchronizable items live only in the data protection keychain, which a Mac app may use only
/// with a provisioning profile authorizing the group. A build signed to run locally has none, so
/// every call throws there.
public struct KeychainRemoteKeyStore: RemoteKeyStore {
    /// The Info.plist key naming the keychain group, `$(AppIdentifierPrefix)me.malstrom.airlift`.
    public static let groupInfoKey = "RemoteKeychainGroup"

    private static let service = "me.malstrom.airlift.remote"
    private static let account = "remote-key"

    private let accessGroup: String

    public init(accessGroup: String) {
        self.accessGroup = accessGroup
    }

    /// The store for the group `bundle`'s Info.plist names.
    public init(bundle: Bundle = .main) {
        self.init(
            accessGroup: bundle.object(forInfoDictionaryKey: Self.groupInfoKey) as? String ?? ""
        )
    }

    public func key() throws -> RemoteKey? {
        var query = baseQuery
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        guard let data = result as? Data, let key = RemoteKey(bytes: data) else {
            throw KeychainError(status: errSecDecode)
        }
        return key
    }

    public func keyCreatingIfNeeded() throws -> RemoteKey {
        if let existing = try key() { return existing }
        let key = RemoteKey.random()
        var attributes = baseQuery
        attributes[kSecValueData] = key.bytes
        attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        attributes[kSecAttrLabel] = "Airlift remote key"
        let status = SecItemAdd(attributes as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return key
        case errSecDuplicateItem:
            // Another process saved a key between the read and the add; use that one.
            guard let saved = try self.key() else { throw KeychainError(status: status) }
            return saved
        default:
            throw KeychainError(status: status)
        }
    }

    private var baseQuery: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: Self.account,
            kSecAttrAccessGroup: accessGroup,
            kSecAttrSynchronizable: true,
            kSecUseDataProtectionKeychain: true,
        ]
    }
}

/// A keychain call that failed, with the system's explanation.
public struct KeychainError: Error, CustomStringConvertible {
    public let status: OSStatus

    public var description: String {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
        return "\(message) (\(status))"
    }
}
