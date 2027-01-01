import CryptoKit
import Foundation
import Security
import NotefoldCore

// MARK: - 24-Word Recovery Key (256-bit Entropy + 8-bit SHA-256 Checksum = 264 bits = 24 x 11-bit)

public enum RecoveryKey24 {
    /// Deterministic 2,048-word unambiguous mnemonic dictionary (no duplicates, zero external deps).
    private static let wordlist: [String] = {
        let onsets = ["b","d","f","g","h","j","k","l","m","n","p","r","s","t","v","z"]
        let vowels = ["a","e","i","o","u"]
        let mid = ["b","d","f","g","k","l","m","n","p","r","s","t"]
        var words: [String] = []
        words.reserveCapacity(2048)
        for o in onsets {
            for v1 in vowels {
                for m in mid {
                    for v2 in vowels {
                        words.append(o + v1 + m + v2)
                        if words.count == 2048 { return words }
                    }
                }
            }
        }
        return words
    }()

    private static let wordToIndex: [String: Int] = {
        var map = [String: Int](minimumCapacity: 2048)
        for (i, w) in wordlist.enumerated() { map[w] = i }
        return map
    }()

    public static func generate() -> (seed: Data, words: [String]) {
        let seed = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return (seed, encode(seed: seed))
    }

    public static func encode(seed: Data) -> [String] {
        precondition(seed.count == 32, "Recovery seed must be 256 bits")
        let checksum = Data(SHA256.hash(data: seed)).first!
        var payload = [UInt8](seed)
        payload.append(checksum) // 33 bytes = 264 bits

        var words: [String] = []
        words.reserveCapacity(24)
        var bitOffset = 0
        for _ in 0..<24 {
            var index = 0
            for b in 0..<11 {
                let pos = bitOffset + b
                let byte = payload[pos / 8]
                let bit = (byte >> (7 - (pos % 8))) & 1
                index = (index << 1) | Int(bit)
            }
            words.append(wordlist[index])
            bitOffset += 11
        }
        return words
    }

    public static func decode(words: [String]) -> Data? {
        let normalized = words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard normalized.count == 24 else { return nil }
        var payload = [UInt8](repeating: 0, count: 33)
        var bitOffset = 0
        for word in normalized {
            guard let index = wordToIndex[word] else { return nil }
            for b in 0..<11 {
                let bit = UInt8((index >> (10 - b)) & 1)
                let pos = bitOffset + b
                payload[pos / 8] |= bit << (7 - (pos % 8))
            }
            bitOffset += 11
        }
        let seed = Data(payload.prefix(32))
        let expected = payload[32]
        let actual = Data(SHA256.hash(data: seed)).first!
        return expected == actual ? seed : nil
    }

    /// Returns 3 deterministic random-like 1-based word indices for user confirmation.
    public static func pickConfirmationIndices(count: Int = 3) -> [Int] {
        var pool = Array(1...24)
        pool.shuffle()
        return Array(pool.prefix(count)).sorted()
    }
}

// MARK: - Envelope Encryption (DEK / KEK + AES-256-GCM + AAD)

public struct EncryptedChunk: Codable, Sendable, Equatable {
    public let keyVersion: Int
    public let aad: String
    public let combinedCiphertext: Data // nonce (12) + ciphertext + tag (16)

    public init(keyVersion: Int, aad: String, combinedCiphertext: Data) {
        self.keyVersion = keyVersion
        self.aad = aad
        self.combinedCiphertext = combinedCiphertext
    }
}

public struct VaultHeader: Codable, Sendable, Equatable {
    public let vaultID: UUID
    public var keyVersion: Int
    public let kdfSalt: Data
    public let kdfMemoryKiB: Int
    public let kdfIterations: Int
    public let kdfParallelism: Int
    public var passphraseWrappedDEK: Data
    public var recoveryWrappedDEK: Data
    public var verificationVector: Data // Encrypted known marker to verify atomic rotation

    public init(
        vaultID: UUID,
        keyVersion: Int = 1,
        kdfSalt: Data,
        kdfMemoryKiB: Int,
        kdfIterations: Int,
        kdfParallelism: Int,
        passphraseWrappedDEK: Data,
        recoveryWrappedDEK: Data,
        verificationVector: Data
    ) {
        self.vaultID = vaultID
        self.keyVersion = keyVersion
        self.kdfSalt = kdfSalt
        self.kdfMemoryKiB = kdfMemoryKiB
        self.kdfIterations = kdfIterations
        self.kdfParallelism = kdfParallelism
        self.passphraseWrappedDEK = passphraseWrappedDEK
        self.recoveryWrappedDEK = recoveryWrappedDEK
        self.verificationVector = verificationVector
    }
}

public enum VaultCryptoError: Swift.Error, Sendable, Equatable {
    case invalidPassphrase
    case invalidRecoveryKey
    case ciphertextTampered
    case rotationVerificationFailed
    case vaultLocked
    case emptyPassphrase
}

public enum EnvelopeEncryption {
    private static let verificationPlaintext = Data("NOTEFOLD_VAULT_VERIFY_V1".utf8)

    public static func makeAAD(vaultID: UUID, docID: UUID, pageID: UUID?, schemaVersion: Int = NotefoldSchemaVersion.current) -> Data {
        let p = pageID?.uuidString ?? "root"
        return Data("v\(schemaVersion)|\(vaultID.uuidString)|\(docID.uuidString)|\(p)".utf8)
    }

    public static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        precondition(status == errSecSuccess, "CSPRNG failure")
        return Data(bytes)
    }

    public static func createVault(
        passphrase: String,
        kdfParams: Argon2id.Parameters = .interactive
    ) throws -> (header: VaultHeader, dek: SymmetricKey, recoveryWords: [String]) {
        guard !passphrase.isEmpty else { throw VaultCryptoError.emptyPassphrase }
        let vaultID = UUID()
        let dek = SymmetricKey(size: .bits256)
        let dekData = dek.withUnsafeBytes { Data($0) }
        let salt = randomBytes(16)

        let kekBytes = try Argon2id.deriveKey(password: Data(passphrase.utf8), salt: salt, parameters: kdfParams)
        let kek = SymmetricKey(data: kekBytes)

        let (recoverySeed, recoveryWords) = RecoveryKey24.generate()
        let recoveryKEK = SymmetricKey(data: recoverySeed)

        let wrapAAD = Data("wrap|\(vaultID.uuidString)|1".utf8)
        let wrappedByPass = try seal(plaintext: dekData, key: kek, aad: wrapAAD)
        let wrappedByRec = try seal(plaintext: dekData, key: recoveryKEK, aad: wrapAAD)
        let verify = try seal(plaintext: verificationPlaintext, key: dek, aad: Data("verify|\(vaultID.uuidString)".utf8))

        let header = VaultHeader(
            vaultID: vaultID,
            keyVersion: 1,
            kdfSalt: salt,
            kdfMemoryKiB: kdfParams.memoryKiB,
            kdfIterations: kdfParams.iterations,
            kdfParallelism: kdfParams.parallelism,
            passphraseWrappedDEK: wrappedByPass,
            recoveryWrappedDEK: wrappedByRec,
            verificationVector: verify
        )
        return (header, dek, recoveryWords)
    }

    public static func unlockWithPassphrase(_ passphrase: String, header: VaultHeader) throws -> SymmetricKey {
        let params = Argon2id.Parameters(
            memoryKiB: header.kdfMemoryKiB,
            iterations: header.kdfIterations,
            parallelism: header.kdfParallelism,
            outputLength: 32
        )
        let kekBytes = try Argon2id.deriveKey(password: Data(passphrase.utf8), salt: header.kdfSalt, parameters: params)
        let kek = SymmetricKey(data: kekBytes)
        let wrapAAD = Data("wrap|\(header.vaultID.uuidString)|\(header.keyVersion)".utf8)
        guard let dekData = try? open(combined: header.passphraseWrappedDEK, key: kek, aad: wrapAAD) else {
            throw VaultCryptoError.invalidPassphrase
        }
        let dek = SymmetricKey(data: dekData)
        guard (try? open(combined: header.verificationVector, key: dek, aad: Data("verify|\(header.vaultID.uuidString)".utf8))) == verificationPlaintext else {
            throw VaultCryptoError.ciphertextTampered
        }
        return dek
    }

    public static func unlockWithRecoveryKey(_ words: [String], header: VaultHeader) throws -> SymmetricKey {
        guard let seed = RecoveryKey24.decode(words: words) else {
            throw VaultCryptoError.invalidRecoveryKey
        }
        let recKEK = SymmetricKey(data: seed)
        let wrapAAD = Data("wrap|\(header.vaultID.uuidString)|\(header.keyVersion)".utf8)
        guard let dekData = try? open(combined: header.recoveryWrappedDEK, key: recKEK, aad: wrapAAD) else {
            throw VaultCryptoError.invalidRecoveryKey
        }
        return SymmetricKey(data: dekData)
    }

    /// Atomic KEK rotation: verifies the new wrapped DEK decrypts the known verification vector before returning updated header.
    public static func rotatePassphrase(
        header: VaultHeader,
        currentDEK: SymmetricKey,
        recoveryWords: [String],
        newPassphrase: String,
        kdfParams: Argon2id.Parameters? = nil
    ) throws -> VaultHeader {
        guard !newPassphrase.isEmpty else { throw VaultCryptoError.emptyPassphrase }
        guard let recSeed = RecoveryKey24.decode(words: recoveryWords) else {
            throw VaultCryptoError.invalidRecoveryKey
        }
        let params = kdfParams ?? Argon2id.Parameters(
            memoryKiB: header.kdfMemoryKiB,
            iterations: header.kdfIterations,
            parallelism: header.kdfParallelism,
            outputLength: 32
        )
        let newVersion = header.keyVersion + 1
        let newSalt = randomBytes(16)
        let newKEKBytes = try Argon2id.deriveKey(password: Data(newPassphrase.utf8), salt: newSalt, parameters: params)
        let newKEK = SymmetricKey(data: newKEKBytes)
        let dekData = currentDEK.withUnsafeBytes { Data($0) }
        let wrapAAD = Data("wrap|\(header.vaultID.uuidString)|\(newVersion)".utf8)

        let newPassWrapped = try seal(plaintext: dekData, key: newKEK, aad: wrapAAD)
        let newRecWrapped = try seal(plaintext: dekData, key: SymmetricKey(data: recSeed), aad: wrapAAD)

        // Verify roundtrip before committing new slot
        let checkData = try open(combined: newPassWrapped, key: newKEK, aad: wrapAAD)
        let checkKey = SymmetricKey(data: checkData)
        guard (try? open(combined: header.verificationVector, key: checkKey, aad: Data("verify|\(header.vaultID.uuidString)".utf8))) == verificationPlaintext else {
            throw VaultCryptoError.rotationVerificationFailed
        }

        return VaultHeader(
            vaultID: header.vaultID,
            keyVersion: newVersion,
            kdfSalt: newSalt,
            kdfMemoryKiB: params.memoryKiB,
            kdfIterations: params.iterations,
            kdfParallelism: params.parallelism,
            passphraseWrappedDEK: newPassWrapped,
            recoveryWrappedDEK: newRecWrapped,
            verificationVector: header.verificationVector
        )
    }

    public static func sealChunk(
        plaintext: Data,
        dek: SymmetricKey,
        vaultID: UUID,
        docID: UUID,
        pageID: UUID? = nil,
        keyVersion: Int = 1,
        schemaVersion: Int = NotefoldSchemaVersion.current
    ) throws -> EncryptedChunk {
        let aadData = makeAAD(vaultID: vaultID, docID: docID, pageID: pageID, schemaVersion: schemaVersion)
        let combined = try seal(plaintext: plaintext, key: dek, aad: aadData)
        return EncryptedChunk(keyVersion: keyVersion, aad: String(decoding: aadData, as: UTF8.self), combinedCiphertext: combined)
    }

    public static func openChunk(
        _ chunk: EncryptedChunk,
        dek: SymmetricKey,
        vaultID: UUID,
        docID: UUID,
        pageID: UUID? = nil,
        schemaVersion: Int = NotefoldSchemaVersion.current
    ) throws -> Data {
        let expectedAAD = makeAAD(vaultID: vaultID, docID: docID, pageID: pageID, schemaVersion: schemaVersion)
        guard Data(chunk.aad.utf8) == expectedAAD else {
            throw VaultCryptoError.ciphertextTampered
        }
        return try open(combined: chunk.combinedCiphertext, key: dek, aad: expectedAAD)
    }

    public static func seal(plaintext: Data, key: SymmetricKey, aad: Data) throws -> Data {
        let nonce = AES.GCM.Nonce()
        let box = try AES.GCM.seal(plaintext, using: key, nonce: nonce, authenticating: aad)
        guard let combined = box.combined else { throw VaultCryptoError.ciphertextTampered }
        return combined
    }

    public static func open(combined: Data, key: SymmetricKey, aad: Data) throws -> Data {
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw VaultCryptoError.ciphertextTampered
        }
    }
}

/// Manages active vault session state in memory and purges ephemeral caches on lock.
public actor VaultSessionManager {
    private var activeHeader: VaultHeader?
    private var activeDEK: SymmetricKey?
    private let tempDecryptedURL: URL
    private let headerStorageURL: URL

    public init(headerStorageURL: URL? = nil, tempDecryptedURL: URL? = nil) {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notefold", isDirectory: true)
        self.headerStorageURL = headerStorageURL ?? appSupport.appendingPathComponent("vault_header.json")
        self.tempDecryptedURL = tempDecryptedURL ?? appSupport.appendingPathComponent("tmp_decrypted", isDirectory: true)
        // Restore non-secret encrypted header metadata (salt, KDF params, wrapped DEK) across launches.
        if let data = try? Data(contentsOf: self.headerStorageURL),
           let loaded = try? JSONDecoder().decode(VaultHeader.self, from: data) {
            self.activeHeader = loaded
        }
    }

    public var isConfigured: Bool { activeHeader != nil }
    public var isUnlocked: Bool { activeDEK != nil }
    public var currentHeader: VaultHeader? { activeHeader }

    public func configure(header: VaultHeader) {
        self.activeHeader = header
        persistHeader(header)
    }

    public func setup(passphrase: String, kdfParams: Argon2id.Parameters = .interactive) throws -> (header: VaultHeader, recoveryWords: [String]) {
        let result = try EnvelopeEncryption.createVault(passphrase: passphrase, kdfParams: kdfParams)
        self.activeHeader = result.header
        self.activeDEK = result.dek
        persistHeader(result.header)
        try ensureExcludedTempDir()
        return (result.header, result.recoveryWords)
    }

    private func persistHeader(_ header: VaultHeader) {
        do {
            try FileManager.default.createDirectory(at: headerStorageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(header)
            try data.write(to: headerStorageURL, options: .atomic)
            FileProtectionHelper.protectComplete(at: headerStorageURL)
            FileProtectionHelper.excludeFromBackup(at: headerStorageURL)
        } catch {
            RedactedLogger.error("vault_header_persist_failed", code: "IO")
        }
    }

    public func unlock(passphrase: String) throws {
        guard let header = activeHeader else { throw VaultCryptoError.vaultLocked }
        let dek = try EnvelopeEncryption.unlockWithPassphrase(passphrase, header: header)
        self.activeDEK = dek
        try ensureExcludedTempDir()
    }

    public func unlockWithRecovery(words: [String]) throws {
        guard let header = activeHeader else { throw VaultCryptoError.vaultLocked }
        let dek = try EnvelopeEncryption.unlockWithRecoveryKey(words, header: header)
        self.activeDEK = dek
        try ensureExcludedTempDir()
    }

    private static func biometricDEKAccount(for vaultID: UUID) -> String {
        "vault_dek_bio_v1_\(vaultID.uuidString)"
    }

    /// Wraps the active DEK inside Keychain protected by `.biometryCurrentSet` (no passphrase stored!).
    public func enrollBiometricUnlock() throws {
        guard let header = activeHeader, let dek = activeDEK else { throw VaultCryptoError.vaultLocked }
        let dekBytes = dek.withUnsafeBytes { Data($0) }
        try KeychainStore.save(
            data: dekBytes,
            account: Self.biometricDEKAccount(for: header.vaultID),
            requireCurrentBiometry: true
        )
    }

    public func clearBiometricUnlock() {
        guard let header = activeHeader else { return }
        KeychainStore.delete(account: Self.biometricDEKAccount(for: header.vaultID))
    }

    /// Unlocks `activeDEK` strictly from a `.biometryCurrentSet` Keychain entry and verifies it against `header.verificationVector`.
    public func unlockWithBiometricKey(context: AnyObject?) throws {
        guard let header = activeHeader else { throw VaultCryptoError.vaultLocked }
        let dekData = try KeychainStore.load(account: Self.biometricDEKAccount(for: header.vaultID), context: context)
        let dek = SymmetricKey(data: dekData)
        guard (try? EnvelopeEncryption.open(
            combined: header.verificationVector,
            key: dek,
            aad: Data("verify|\(header.vaultID.uuidString)".utf8)
        )) == Data("NOTEFOLD_VAULT_VERIFY_V1".utf8) else {
            throw VaultCryptoError.ciphertextTampered
        }
        self.activeDEK = dek
        try ensureExcludedTempDir()
    }

    public func lock() {
        activeDEK = nil
        purgeTempDecrypted()
    }

    public func encrypt(data: Data, docID: UUID, pageID: UUID? = nil) throws -> EncryptedChunk {
        guard let header = activeHeader, let dek = activeDEK else { throw VaultCryptoError.vaultLocked }
        return try EnvelopeEncryption.sealChunk(plaintext: data, dek: dek, vaultID: header.vaultID, docID: docID, pageID: pageID, keyVersion: header.keyVersion)
    }

    public func decrypt(_ chunk: EncryptedChunk, docID: UUID, pageID: UUID? = nil) throws -> Data {
        guard let header = activeHeader, let dek = activeDEK else { throw VaultCryptoError.vaultLocked }
        return try EnvelopeEncryption.openChunk(chunk, dek: dek, vaultID: header.vaultID, docID: docID, pageID: pageID)
    }

    private func ensureExcludedTempDir() throws {
        var dir = tempDecryptedURL
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
    }

    public func purgeTempDecrypted() {
        let fm = FileManager.default
        if fm.fileExists(atPath: tempDecryptedURL.path) {
            try? fm.removeItem(at: tempDecryptedURL)
        }
    }
}
