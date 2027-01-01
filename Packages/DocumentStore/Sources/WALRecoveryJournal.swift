import CryptoKit
import Foundation
import InkEngine
import NotefoldCore
import SecurityKit

/// Append-only crash-recovery WAL journal stored under Application Support/Notefold/wal_journal/.
/// Guarantees 0 committed strokes lost on abnormal termination (ST-05).
public actor WALRecoveryJournal {
    public struct JournalEntry: Codable, Sendable, Equatable {
        public let id: UUID
        public let documentID: UUID
        public let documentTitle: String
        public let pageID: UUID
        public let pageIndex: Int
        public let strokesData: Data
        public let pkDrawingData: Data?
        public let strokeCount: Int
        public let checksum: String
        public let timestamp: Date
    }

    public let journalDir: URL

    public init(journalDir: URL) {
        self.journalDir = journalDir
        try? FileManager.default.createDirectory(at: journalDir, withIntermediateDirectories: true)
        FileProtectionHelper.protectComplete(at: journalDir)
    }

    public func append(
        documentID: UUID,
        documentTitle: String,
        pageID: UUID,
        pageIndex: Int,
        strokes: [VectorStroke]
    ) throws -> JournalEntry {
        let encoded = try StrokeBinaryCodec.encode(strokes)
        let checksum = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
        let entry = JournalEntry(
            id: UUID(),
            documentID: documentID,
            documentTitle: documentTitle,
            pageID: pageID,
            pageIndex: pageIndex,
            strokesData: encoded,
            pkDrawingData: nil,
            strokeCount: strokes.count,
            checksum: checksum,
            timestamp: Date()
        )
        return try write(entry)
    }

    public func appendPencilKit(
        documentID: UUID,
        documentTitle: String,
        pageID: UUID,
        pageIndex: Int,
        pkData: Data
    ) throws -> JournalEntry {
        let checksum = SHA256.hash(data: pkData).map { String(format: "%02x", $0) }.joined()
        let entry = JournalEntry(
            id: UUID(),
            documentID: documentID,
            documentTitle: documentTitle,
            pageID: pageID,
            pageIndex: pageIndex,
            strokesData: Data(),
            pkDrawingData: pkData,
            strokeCount: 1,
            checksum: checksum,
            timestamp: Date()
        )
        return try write(entry)
    }

    private func write(_ entry: JournalEntry) throws -> JournalEntry {
        let data = try JSONEncoder().encode(entry)
        let url = journalDir.appendingPathComponent("\(Int64(entry.timestamp.timeIntervalSince1970 * 1000))_\(entry.id.uuidString).wal")
        let fm = FileManager.default
        try fm.createDirectory(at: journalDir, withIntermediateDirectories: true)
        fm.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try handle.close()
        FileProtectionHelper.protectComplete(at: url)
        return entry
    }

    /// Clears WAL entries for a document/page after atomic bundle checkpoint succeeds.
    public func markCheckpointed(documentID: UUID, pageID: UUID) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: journalDir, includingPropertiesForKeys: nil) else { return }
        for url in files where url.pathExtension == "wal" {
            if let data = try? Data(contentsOf: url),
               let entry = try? JSONDecoder().decode(JournalEntry.self, from: data),
               entry.documentID == documentID && entry.pageID == pageID {
                try? fm.removeItem(at: url)
            }
        }
    }

    /// Scans for uncommitted WAL entries on launch for the mandatory non-blocking Crash-Recovery Banner.
    public func detectPendingRecoveryCandidates() -> [CrashRecoveryCandidate] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: journalDir, includingPropertiesForKeys: nil) else { return [] }
        var latestByPage: [String: JournalEntry] = [:]
        for url in files where url.pathExtension == "wal" {
            guard let data = try? Data(contentsOf: url),
                  let entry = try? JSONDecoder().decode(JournalEntry.self, from: data) else {
                continue
            }
            // Verify checksum integrity before surfacing recovery candidate.
            let hashedPayload = entry.pkDrawingData ?? entry.strokesData
            let actual = SHA256.hash(data: hashedPayload).map { String(format: "%02x", $0) }.joined()
            guard actual == entry.checksum else { continue }
            let key = "\(entry.documentID.uuidString)_\(entry.pageID.uuidString)"
            if let prev = latestByPage[key], prev.timestamp >= entry.timestamp { continue }
            latestByPage[key] = entry
        }
        return latestByPage.values
            .sorted { $0.timestamp > $1.timestamp }
            .map {
                CrashRecoveryCandidate(
                    id: $0.id,
                    documentID: $0.documentID,
                    documentTitle: $0.documentTitle,
                    pageIndex: $0.pageIndex,
                    uncommittedStrokeCount: $0.strokeCount,
                    capturedAt: $0.timestamp,
                    walChecksum: String($0.checksum.prefix(12))
                )
            }
    }

    public func loadEntry(id: UUID) -> JournalEntry? {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: journalDir, includingPropertiesForKeys: nil) else { return nil }
        for url in files where url.lastPathComponent.contains(id.uuidString) {
            guard let data = try? Data(contentsOf: url),
                  let entry = try? JSONDecoder().decode(JournalEntry.self, from: data) else { continue }
            let hashedPayload = entry.pkDrawingData ?? entry.strokesData
            let actual = SHA256.hash(data: hashedPayload).map { String(format: "%02x", $0) }.joined()
            return actual == entry.checksum ? entry : nil
        }
        return nil
    }

    public func discard(candidateID: UUID) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: journalDir, includingPropertiesForKeys: nil) else { return }
        for url in files where url.lastPathComponent.contains(candidateID.uuidString) {
            try? fm.removeItem(at: url)
        }
    }
}
