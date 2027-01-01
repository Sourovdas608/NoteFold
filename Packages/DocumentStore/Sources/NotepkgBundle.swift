import CryptoKit
import Foundation
import InkEngine
import NotefoldCore
import SecurityKit

// MARK: - Portable .notepkg Bundle (Strictly NO search_index.sqlite inside!)

public struct NotepkgManifest: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var document: NotefoldDocument
    public var pages: [Page]
    public var bookmarks: [BookmarkItem]
    public var encryptionHeader: VaultHeader?

    public init(
        schemaVersion: Int = NotefoldSchemaVersion.current,
        document: NotefoldDocument,
        pages: [Page],
        bookmarks: [BookmarkItem] = [],
        encryptionHeader: VaultHeader? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.document = document
        self.pages = pages
        self.bookmarks = bookmarks
        self.encryptionHeader = encryptionHeader
    }
}

public struct PageElementsPayload: Codable, Sendable, Equatable {
    public var stickyNotes: [StickyNoteItem]
    public var tapeStrips: [TapeStripItem]
    public var whiteboardObjects: [WhiteboardObject]

    public init(
        stickyNotes: [StickyNoteItem] = [],
        tapeStrips: [TapeStripItem] = [],
        whiteboardObjects: [WhiteboardObject] = []
    ) {
        self.stickyNotes = stickyNotes
        self.tapeStrips = tapeStrips
        self.whiteboardObjects = whiteboardObjects
    }
}

public struct PageHistoryDelta: Codable, Sendable, Equatable {
    public let revision: PageRevision
    public let strokesData: Data
    public let elements: PageElementsPayload
}

public enum NotepkgError: Swift.Error, Sendable, Equatable {
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case corruptManifest(String)
    case insufficientDiskSpace
    case bundleNotFound
    case integrityCheckFailed
}

public struct BackupManifest: Codable, Sendable, Equatable {
    public let createdAt: Date
    public let appVersion: String
    public let schemaVersion: Int
    public let documentCount: Int
    public let fileChecksums: [String: String] // relativePath -> sha256 hex
}

public struct NotepkgStore: Sendable {
    public let notebooksRootURL: URL
    public let maxHistoryDeltasPerPage: Int

    public init(notebooksRootURL: URL, maxHistoryDeltasPerPage: Int = 25) {
        self.notebooksRootURL = notebooksRootURL
        self.maxHistoryDeltasPerPage = maxHistoryDeltasPerPage
    }

    public func bundleURL(for docID: UUID) -> URL {
        notebooksRootURL.appendingPathComponent("\(docID.uuidString).notepkg", isDirectory: true)
    }

    public func deleteBundle(docID: UUID) throws {
        let url = bundleURL(for: docID)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
    }

    public func ensureDirectories(for docID: UUID) throws -> URL {
        let root = bundleURL(for: docID)
        let fm = FileManager.default
        for sub in ["pages", "pages/history", "source", "annotations", "assets", "thumbnails"] {
            try fm.createDirectory(at: root.appendingPathComponent(sub, isDirectory: true), withIntermediateDirectories: true)
        }
        FileProtectionHelper.protectComplete(at: root)
        return root
    }

    public func saveManifest(_ manifest: NotepkgManifest) throws {
        try checkDiskSpaceAvailable()
        let root = try ensureDirectories(for: manifest.document.id)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(manifest)
        try atomicWrite(data: data, to: root.appendingPathComponent("manifest.json"))
    }

    /// Loads manifest safely. Rejects unsupported future schemaVersion WITHOUT modifying source bytes (ST-14).
    public func loadManifest(docID: UUID) throws -> NotepkgManifest {
        let url = bundleURL(for: docID).appendingPathComponent("manifest.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw NotepkgError.bundleNotFound
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            // Peek schemaVersion first before full decode so future schemas fail clearly.
            if let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let version = raw["schemaVersion"] as? Int,
               !NotefoldSchemaVersion.isSupported(version) {
                throw NotepkgError.unsupportedSchemaVersion(found: version, supported: NotefoldSchemaVersion.current)
            }
            let manifest = try decoder.decode(NotepkgManifest.self, from: data)
            guard NotefoldSchemaVersion.isSupported(manifest.schemaVersion) else {
                throw NotepkgError.unsupportedSchemaVersion(found: manifest.schemaVersion, supported: NotefoldSchemaVersion.current)
            }
            return manifest
        } catch let e as NotepkgError {
            throw e
        } catch {
            throw NotepkgError.corruptManifest(error.localizedDescription)
        }
    }

    /// Loads all supported `.notepkg` manifests in `notebooksRootURL`, skipping corrupt/unsupported bundles safely.
    public func loadAllManifests() -> [NotepkgManifest] {
        let fm = FileManager.default
        let resolvedRoot = notebooksRootURL.resolvingSymlinksInPath().standardizedFileURL
        guard let items = try? fm.contentsOfDirectory(at: resolvedRoot, includingPropertiesForKeys: nil) else {
            return []
        }
        var results: [NotepkgManifest] = []
        for url in items where url.pathExtension == "notepkg" {
            let name = url.deletingPathExtension().lastPathComponent
            guard let id = UUID(uuidString: name) else { continue }
            if let manifest = try? loadManifest(docID: id) {
                results.append(manifest)
            }
        }
        return results.sorted { $0.document.modifiedAt > $1.document.modifiedAt }
    }

    public func loadSourcePDF(docID: UUID) -> Data? {
        try? Data(contentsOf: sourcePDFURL(for: docID))
    }

    public func saveJSON<T: Encodable>(_ value: T, relativePath: String, docID: UUID) throws {
        let root = try ensureDirectories(for: docID)
        let target = try ZipSlipValidator.validatedDestination(entryRelativePath: relativePath, inside: root)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try atomicWrite(data: try encoder.encode(value), to: target)
    }

    public func loadJSON<T: Decodable>(_ type: T.Type, relativePath: String, docID: UUID) -> T? {
        let root = bundleURL(for: docID)
        guard let target = try? ZipSlipValidator.validatedDestination(entryRelativePath: relativePath, inside: root),
              let data = try? Data(contentsOf: target) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    /// Exports a portable copy of a `.notepkg` bundle to `destinationDir/<docTitle>.notepkg`.
    public func exportBundleCopy(docID: UUID, safeFileName: String, to destinationDir: URL) throws -> URL {
        let src = bundleURL(for: docID)
        let fm = FileManager.default
        guard fm.fileExists(atPath: src.path) else { throw NotepkgError.bundleNotFound }
        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)
        let clean = safeFileName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: "..", with: "")
        let dest = destinationDir.appendingPathComponent("\(clean.isEmpty ? docID.uuidString : clean).notepkg", isDirectory: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: src, to: dest)
        return dest
    }

    public func savePageStrokes(_ strokes: [VectorStroke], docID: UUID, pageID: UUID) throws {
        try checkDiskSpaceAvailable()
        let root = try ensureDirectories(for: docID)
        let encoded = try StrokeBinaryCodec.encode(strokes)
        try atomicWrite(data: encoded, to: root.appendingPathComponent("pages/\(pageID.uuidString).strokes"))
    }

    public func loadPageStrokes(docID: UUID, pageID: UUID) throws -> [VectorStroke] {
        let url = bundleURL(for: docID).appendingPathComponent("pages/\(pageID.uuidString).strokes")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try StrokeBinaryCodec.decode(try Data(contentsOf: url))
    }

    public func savePencilKitData(_ data: Data, docID: UUID, pageID: UUID) throws {
        try checkDiskSpaceAvailable()
        let root = try ensureDirectories(for: docID)
        try atomicWrite(data: data, to: root.appendingPathComponent("pages/\(pageID.uuidString).pkdrawing"))
    }

    public func loadPencilKitData(docID: UUID, pageID: UUID) -> Data? {
        let url = bundleURL(for: docID).appendingPathComponent("pages/\(pageID.uuidString).pkdrawing")
        return try? Data(contentsOf: url)
    }

    public func savePageElements(_ payload: PageElementsPayload, docID: UUID, pageID: UUID) throws {
        try checkDiskSpaceAvailable()
        let root = try ensureDirectories(for: docID)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try atomicWrite(data: try encoder.encode(payload), to: root.appendingPathComponent("pages/\(pageID.uuidString).elements.json"))
    }

    public func loadPageElements(docID: UUID, pageID: UUID) -> PageElementsPayload {
        let url = bundleURL(for: docID).appendingPathComponent("pages/\(pageID.uuidString).elements.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(PageElementsPayload.self, from: data) else {
            return PageElementsPayload()
        }
        return decoded
    }

    public func savePDFAnnotations(_ records: [PDFAnnotationRecord], docID: UUID) throws {
        let root = try ensureDirectories(for: docID)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try atomicWrite(data: try encoder.encode(records), to: root.appendingPathComponent("annotations/pdf_annotations.json"))
    }

    public func loadPDFAnnotations(docID: UUID) -> [PDFAnnotationRecord] {
        let url = bundleURL(for: docID).appendingPathComponent("annotations/pdf_annotations.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let decoded = try? decoder.decode([PDFAnnotationRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveSourcePDF(_ data: Data, docID: UUID) throws -> String {
        let root = try ensureDirectories(for: docID)
        let target = root.appendingPathComponent("source/original.pdf")
        try atomicWrite(data: data, to: target)
        return sha256Hex(data)
    }

    public func sourcePDFURL(for docID: UUID) -> URL {
        bundleURL(for: docID).appendingPathComponent("source/original.pdf")
    }

    /// Content-addressed deduplicated asset storage (`assets/<sha256>.<ext>`).
    public func storeAsset(data: Data, fileExtension: String, docID: UUID, stripEXIF: Bool = true) throws -> String {
        let root = try ensureDirectories(for: docID)
        let cleanExt = fileExtension.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var payload = data
        if stripEXIF && (cleanExt == "png" || cleanExt == "jpg" || cleanExt == "jpeg") {
            let fmt: EXIFMetadataStripper.Format = cleanExt == "png" ? .png : .jpeg(quality: 0.90)
            payload = EXIFMetadataStripper.strip(imageData: data, format: fmt) ?? data
        }
        let digest = sha256Hex(payload)
        let relName = "\(digest).\(cleanExt.isEmpty ? "bin" : cleanExt)"
        let url = root.appendingPathComponent("assets/\(relName)")
        if !FileManager.default.fileExists(atPath: url.path) {
            try atomicWrite(data: payload, to: url)
        }
        return relName
    }

    // MARK: - Per-Page Version History Deltas (Bounded Pruning)

    public func saveHistoryCheckpoint(
        docID: UUID,
        pageID: UUID,
        strokes: [VectorStroke],
        elements: PageElementsPayload,
        summary: String,
        authorDevice: String = "This iPad"
    ) throws -> PageRevision {
        let root = try ensureDirectories(for: docID)
        let historyDir = root.appendingPathComponent("pages/history", isDirectory: true)
        let existing = listHistoryRevisions(docID: docID, pageID: pageID)
        let nextRev = (existing.map(\.revNumber).max() ?? 0) + 1
        let fileName = "\(pageID.uuidString)_r\(nextRev).delta"
        let revision = PageRevision(
            pageID: pageID,
            documentID: docID,
            revNumber: nextRev,
            deltaRef: fileName,
            summary: summary,
            authorDevice: authorDevice
        )
        let delta = PageHistoryDelta(
            revision: revision,
            strokesData: try StrokeBinaryCodec.encode(strokes),
            elements: elements
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try atomicWrite(data: try encoder.encode(delta), to: historyDir.appendingPathComponent(fileName))

        // Prune oldest checkpoints beyond retention cap.
        let updated = listHistoryRevisions(docID: docID, pageID: pageID)
        if updated.count > maxHistoryDeltasPerPage {
            for old in updated.dropLast(maxHistoryDeltasPerPage) {
                try? FileManager.default.removeItem(at: historyDir.appendingPathComponent(old.deltaRef))
            }
        }
        return revision
    }

    public func listHistoryRevisions(docID: UUID, pageID: UUID) -> [PageRevision] {
        let historyDir = bundleURL(for: docID).appendingPathComponent("pages/history", isDirectory: true)
        guard let items = try? FileManager.default.contentsOfDirectory(at: historyDir, includingPropertiesForKeys: nil) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let prefix = "\(pageID.uuidString)_r"
        return items
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "delta" }
            .compactMap { url -> PageRevision? in
                guard let data = try? Data(contentsOf: url),
                      let delta = try? decoder.decode(PageHistoryDelta.self, from: data) else {
                    return nil
                }
                return delta.revision
            }
            .sorted { $0.revNumber < $1.revNumber }
    }

    public func loadHistoryDelta(docID: UUID, deltaRef: String) throws -> PageHistoryDelta {
        let historyDir = bundleURL(for: docID).appendingPathComponent("pages/history", isDirectory: true)
        let url = try ZipSlipValidator.validatedDestination(entryRelativePath: deltaRef, inside: historyDir)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PageHistoryDelta.self, from: try Data(contentsOf: url))
    }

    // MARK: - Backup & Restore Preview with Checksum Verification

    public func createBackupSnapshot(to destinationURL: URL) throws -> BackupManifest {
        let fm = FileManager.default
        try fm.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        var checksums: [String: String] = [:]
        var docCount = 0

        let canonicalRoot = notebooksRootURL.resolvingSymlinksInPath().standardizedFileURL
        let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"

        if let bundles = try? fm.contentsOfDirectory(at: canonicalRoot, includingPropertiesForKeys: nil) {
            for bundle in bundles where bundle.pathExtension == "notepkg" {
                docCount += 1
                let enumerator = fm.enumerator(at: bundle, includingPropertiesForKeys: [.isRegularFileKey])
                while let fileURL = enumerator?.nextObject() as? URL {
                    let isFile = (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                    guard isFile else { continue }
                    let canonicalFile = fileURL.resolvingSymlinksInPath().standardizedFileURL
                    guard canonicalFile.path.hasPrefix(rootPrefix) else { continue }
                    let rel = String(canonicalFile.path.dropFirst(rootPrefix.count))
                    let dest = try ZipSlipValidator.validatedDestination(entryRelativePath: rel, inside: destinationURL)
                    try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let bytes = try Data(contentsOf: canonicalFile)
                    try atomicWrite(data: bytes, to: dest)
                    checksums[rel] = sha256Hex(bytes)
                }
            }
        }
        let manifest = BackupManifest(
            createdAt: Date(),
            appVersion: "1.0.0",
            schemaVersion: NotefoldSchemaVersion.current,
            documentCount: docCount,
            fileChecksums: checksums
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try atomicWrite(data: try encoder.encode(manifest), to: destinationURL.appendingPathComponent("backup_manifest.json"))
        return manifest
    }

    public func verifyBackup(at backupURL: URL) throws -> BackupManifest {
        let manifestURL = backupURL.appendingPathComponent("backup_manifest.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(BackupManifest.self, from: try Data(contentsOf: manifestURL))
        guard NotefoldSchemaVersion.isSupported(manifest.schemaVersion) else {
            throw NotepkgError.unsupportedSchemaVersion(found: manifest.schemaVersion, supported: NotefoldSchemaVersion.current)
        }
        for (rel, expectedHash) in manifest.fileChecksums {
            let fileURL = try ZipSlipValidator.validatedDestination(entryRelativePath: rel, inside: backupURL)
            guard let bytes = try? Data(contentsOf: fileURL), sha256Hex(bytes) == expectedHash else {
                throw NotepkgError.integrityCheckFailed
            }
        }
        return manifest
    }

    // MARK: - Atomic Temp Write + fsync + Replace

    public func atomicWrite(data: Data, to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let tmp = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString).tmp")
        fm.createFile(atPath: tmp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: tmp)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize() // fsync to durable storage
            try handle.close()
        } catch {
            try? handle.close()
            try? fm.removeItem(at: tmp)
            throw error
        }
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: tmp)
        } else {
            try fm.moveItem(at: tmp, to: destination)
        }
        FileProtectionHelper.protectComplete(at: destination)
    }

    private func checkDiskSpaceAvailable(minimumBytes: Int64 = 16 * 1024 * 1024) throws {
        if let vals = try? notebooksRootURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let free = vals.volumeAvailableCapacityForImportantUsage,
           free > 0 && free < minimumBytes {
            throw NotepkgError.insufficientDiskSpace
        }
    }

    public func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
