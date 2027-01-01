import Foundation
import Security
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

// MARK: - Keychain Store (kSecAttrAccessibleWhenUnlockedThisDeviceOnly)

public enum KeychainError: Swift.Error, Sendable, Equatable {
    case unexpectedStatus(OSStatus)
    case itemNotFound
    case accessControlCreationFailed
}

public enum KeychainStore {
    public static let serviceName = "com.notefold.app.vault"

    public static func save(
        data: Data,
        account: String,
        service: String = serviceName,
        requireCurrentBiometry: Bool = false
    ) throws {
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
        ]

        if requireCurrentBiometry {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(
                kCFAllocatorDefault,
                kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                .biometryCurrentSet,
                &error
            ) else {
                throw KeychainError.accessControlCreationFailed
            }
            query[kSecAttrAccessControl as String] = access
        } else {
            query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public static func load(account: String, service: String = serviceName, context: AnyObject? = nil) throws -> Data {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        #if canImport(LocalAuthentication)
        if let laContext = context as? LAContext {
            query[kSecUseAuthenticationContext as String] = laContext
        }
        #endif

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { throw KeychainError.itemNotFound }
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainError.unexpectedStatus(status)
        }
        return data
    }

    public static func delete(account: String, service: String = serviceName) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Generates or loads a 256-bit raw CSPRNG key for workspace-global search_index.sqlite encryption.
    public static func loadOrCreateIndexKey(account: String = "search_index_key_v1") throws -> Data {
        if let existing = try? load(account: account) {
            return existing
        }
        let fresh = EnvelopeEncryption.randomBytes(32)
        try save(data: fresh, account: account)
        return fresh
    }
}

// MARK: - Biometric Authentication (.biometryCurrentSet aware)

public enum BiometricResult: Sendable, Equatable {
    case authenticated
    case biometryEnrollmentChanged // Forces passphrase re-verification (ST-19)
    case cancelled
    case unavailable(String)
    case failed(String)
}

public enum BiometricAuthOutcome: @unchecked Sendable {
    case authenticated(context: AnyObject?)
    case biometryEnrollmentChanged
    case cancelled
    case unavailable(String)
    case failed(String)
}

public enum BiometricAuthService {
    public static var isBiometryAvailable: Bool {
        #if canImport(LocalAuthentication)
        let ctx = LAContext()
        var err: NSError?
        return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        #else
        return false
        #endif
    }

    public static var biometryLabel: String {
        #if canImport(LocalAuthentication)
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
        #else
        return "Biometrics"
        #endif
    }

    public static func authenticate(reason: String = "Unlock your encrypted Notefold Vault") async -> BiometricResult {
        switch await authenticateWithContext(reason: reason) {
        case .authenticated: return .authenticated
        case .biometryEnrollmentChanged: return .biometryEnrollmentChanged
        case .cancelled: return .cancelled
        case .unavailable(let m): return .unavailable(m)
        case .failed(let m): return .failed(m)
        }
    }

    public static func authenticateWithContext(reason: String = "Unlock your encrypted Notefold Vault") async -> BiometricAuthOutcome {
        #if canImport(LocalAuthentication)
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Use Passphrase"
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            return .unavailable(err?.localizedDescription ?? "Biometrics unavailable")
        }
        do {
            let ok = try await ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            return ok ? .authenticated(context: ctx) : .failed("Authentication did not succeed.")
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .userFallback, .systemCancel:
                return .cancelled
            case .biometryLockout:
                return .biometryEnrollmentChanged
            default:
                return .failed(laError.localizedDescription)
            }
        } catch {
            return .failed(error.localizedDescription)
        }
        #else
        return .unavailable("LocalAuthentication unavailable on this platform")
        #endif
    }
}
