import Foundation
import NotefoldCore
import SecurityKit
import SQLite3

/// Hook for attaching SQLCipher 4 PRAGMA key when the SQLCipher binary target is linked.
public protocol DatabaseEncryptionProvider: Sendable {
    func configureConnection(_ db: OpaquePointer?) throws
    var cipherLabel: String { get }
}

public struct NativeFileProtectionProvider: DatabaseEncryptionProvider {
    public let cipherLabel: String = "NSFileProtectionComplete (SQLCipher 4 C binary not yet linked)"
    public init() {}
    public func configureConnection(_ db: OpaquePointer?) throws {
        // Requires linking third-party SQLCipher 4 (BSD-3-Clause) binary before calling sqlite3_key_v2(...).
    }
}

/// Workspace-global search index (`Application Support/Notefold/index/search_index.sqlite`).
/// Uses SQLite3 WAL + FTS5 full-text search + Float32 cosine vector embeddings.
/// Strictly NEVER embedded inside `.notepkg`, and enforces Locked-Vault Exclusion at BOTH
/// ingestion and query time (ST-18).
public actor SearchIndexDatabase {
    public let databaseURL: URL
    nonisolated(unsafe) private var db: OpaquePointer?
    private let encryptionProvider: any DatabaseEncryptionProvider

    public init(
        databaseURL: URL,
        encryptionProvider: any DatabaseEncryptionProvider = NativeFileProtectionProvider()
    ) throws {
        self.databaseURL = databaseURL
        self.encryptionProvider = encryptionProvider
        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(databaseURL.path, &handle, flags, nil) == SQLITE_OK, let opened = handle else {
            throw NSError(domain: "Notefold.SearchIndex", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to open search_index.sqlite"])
        }
        self.db = opened
        try encryptionProvider.configureConnection(opened)
        FileProtectionHelper.protectComplete(at: databaseURL)
        FileProtectionHelper.excludeFromBackup(at: databaseURL)
        try Self.createSchema(on: opened)
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    public var encryptionDescription: String { encryptionProvider.cipherLabel }

    private static func exec(_ sql: String, on handle: OpaquePointer?) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite error"
            sqlite3_free(errMsg)
            throw NSError(domain: "Notefold.SearchIndex", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    private static func createSchema(on handle: OpaquePointer?) throws {
        try exec("PRAGMA busy_timeout = 3000;", on: handle)
        try exec("PRAGMA journal_mode=WAL;", on: handle)
        try exec("PRAGMA synchronous=NORMAL;", on: handle)
        try exec("""
        CREATE TABLE IF NOT EXISTS index_meta (
            chunk_id TEXT PRIMARY KEY,
            doc_id TEXT NOT NULL,
            doc_title TEXT NOT NULL,
            doc_type TEXT NOT NULL,
            page_index INTEGER NOT NULL,
            source_type TEXT NOT NULL,
            confidence REAL NOT NULL,
            is_cloud_excluded INTEGER NOT NULL DEFAULT 0,
            ts_start REAL,
            ts_end REAL,
            embedding BLOB
        );
        """, on: handle)
        try exec("""
        CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
            chunk_id UNINDEXED,
            doc_title,
            body,
            tokenize='unicode61 remove_diacritics 2'
        );
        """, on: handle)
    }

    private func lastErrorMessage() -> String {
        guard let db, let c = sqlite3_errmsg(db) else { return "SQLite error" }
        return String(cString: c)
    }

    private func sqliteError(code: Int = 3, _ context: String) -> NSError {
        NSError(domain: "Notefold.SearchIndex", code: code, userInfo: [NSLocalizedDescriptionKey: "\(context): \(lastErrorMessage())"])
    }

    private func withTransaction<T>(_ body: () throws -> T) throws -> T {
        try Self.exec("BEGIN IMMEDIATE;", on: db)
        do {
            let result = try body()
            try Self.exec("COMMIT;", on: db)
            return result
        } catch {
            try? Self.exec("ROLLBACK;", on: db)
            throw error
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            throw sqliteError("sqlite3_prepare_v2 failed")
        }
        return prepared
    }

    private func stepDone(_ stmt: OpaquePointer, context: String) throws {
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE else {
            throw sqliteError(code: Int(rc), context)
        }
    }

    /// Indexes a document chunk ONLY if `isLockedVault == false` (vault fence enforced at ingestion!).
    public func upsertChunk(
        chunkID: String,
        document: NotefoldDocument,
        pageIndex: Int,
        body: String,
        sourceType: SearchSourceType,
        confidence: Double = 1.0,
        embedding: [Float]? = nil,
        timestampRange: ClosedRange<Double>? = nil
    ) throws {
        // VAULT FENCE: Locked vault content MUST NEVER enter search_index.sqlite.
        if document.isLockedVault {
            try removeDocument(documentID: document.id)
            return
        }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        try withTransaction {
            try deleteChunkUnlocked(chunkID: chunkID)

            let metaSQL = """
            INSERT INTO index_meta (chunk_id, doc_id, doc_title, doc_type, page_index, source_type, confidence, is_cloud_excluded, ts_start, ts_end, embedding)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """
            let stmt = try prepare(metaSQL)
            defer { sqlite3_finalize(stmt) }

            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            sqlite3_bind_text(stmt, 1, chunkID, -1, transient)
            sqlite3_bind_text(stmt, 2, document.id.uuidString, -1, transient)
            sqlite3_bind_text(stmt, 3, document.title, -1, transient)
            sqlite3_bind_text(stmt, 4, document.type.rawValue, -1, transient)
            sqlite3_bind_int(stmt, 5, Int32(pageIndex))
            sqlite3_bind_text(stmt, 6, sourceType.rawValue, -1, transient)
            sqlite3_bind_double(stmt, 7, confidence)
            sqlite3_bind_int(stmt, 8, document.cloudAIExcluded ? 1 : 0)
            if let tr = timestampRange {
                sqlite3_bind_double(stmt, 9, tr.lowerBound)
                sqlite3_bind_double(stmt, 10, tr.upperBound)
            } else {
                sqlite3_bind_null(stmt, 9)
                sqlite3_bind_null(stmt, 10)
            }
            if let emb = embedding, !emb.isEmpty {
                _ = emb.withUnsafeBytes { raw in
                    sqlite3_bind_blob(stmt, 11, raw.baseAddress, Int32(raw.count), transient)
                }
            } else {
                sqlite3_bind_null(stmt, 11)
            }
            try stepDone(stmt, context: "INSERT index_meta failed")

            let ftsSQL = "INSERT INTO chunks_fts (chunk_id, doc_title, body) VALUES (?, ?, ?);"
            let ftsStmt = try prepare(ftsSQL)
            defer { sqlite3_finalize(ftsStmt) }
            sqlite3_bind_text(ftsStmt, 1, chunkID, -1, transient)
            sqlite3_bind_text(ftsStmt, 2, document.title, -1, transient)
            sqlite3_bind_text(ftsStmt, 3, trimmed, -1, transient)
            try stepDone(ftsStmt, context: "INSERT chunks_fts failed")
        }
    }

    public func deleteChunk(chunkID: String) throws {
        try withTransaction {
            try deleteChunkUnlocked(chunkID: chunkID)
        }
    }

    private func deleteChunkUnlocked(chunkID: String) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for sql in ["DELETE FROM index_meta WHERE chunk_id = ?;", "DELETE FROM chunks_fts WHERE chunk_id = ?;"] {
            let stmt = try prepare(sql)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, chunkID, -1, transient)
            try stepDone(stmt, context: "DELETE chunk failed")
        }
    }

    public func removeDocument(documentID: UUID) throws {
        let docStr = documentID.uuidString
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        try withTransaction {
            let stmt = try prepare("DELETE FROM chunks_fts WHERE chunk_id IN (SELECT chunk_id FROM index_meta WHERE doc_id = ?);")
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, docStr, -1, transient)
            try stepDone(stmt, context: "DELETE chunks_fts by doc failed")

            let metaStmt = try prepare("DELETE FROM index_meta WHERE doc_id = ?;")
            defer { sqlite3_finalize(metaStmt) }
            sqlite3_bind_text(metaStmt, 1, docStr, -1, transient)
            try stepDone(metaStmt, context: "DELETE index_meta by doc failed")
        }
    }

    /// Keyword search via FTS5 BM25 with scope + vault exclusion + cloud exclusion guards.
    public func search(
        query rawQuery: String,
        allowedDocumentIDs: Set<UUID>? = nil,
        excludeCloudRestricted: Bool = false,
        lockedVaultIDs: Set<UUID> = [],
        limit: Int = 30
    ) -> [SearchResultItem] {
        let safeQuery = sanitizeFTSQuery(rawQuery)
        guard !safeQuery.isEmpty else { return [] }

        let sql = """
        SELECT m.doc_id, m.doc_title, m.doc_type, m.page_index, m.source_type,
               m.confidence, m.is_cloud_excluded, m.ts_start, m.ts_end,
               snippet(chunks_fts, 2, '[', ']', '…', 18), bm25(chunks_fts)
        FROM chunks_fts
        JOIN index_meta m ON chunks_fts.chunk_id = m.chunk_id
        WHERE chunks_fts MATCH ?
        ORDER BY bm25(chunks_fts)
        LIMIT ?;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, safeQuery, -1, transient)
        sqlite3_bind_int(stmt, 2, Int32(limit * 3))

        var results: [SearchResultItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let docIDStr = columnString(stmt, 0), let docID = UUID(uuidString: docIDStr) else { continue }
            if lockedVaultIDs.contains(docID) { continue }
            if let allowed = allowedDocumentIDs, !allowed.contains(docID) { continue }
            let isCloudExcluded = sqlite3_column_int(stmt, 6) != 0
            if excludeCloudRestricted && isCloudExcluded { continue }

            let title = columnString(stmt, 1) ?? "Untitled"
            let docType = DocumentType(rawValue: columnString(stmt, 2) ?? "") ?? .notebook
            let pageIndex = Int(sqlite3_column_int(stmt, 3))
            let source = SearchSourceType(rawValue: columnString(stmt, 4) ?? "") ?? .typed
            let confidence = sqlite3_column_double(stmt, 5)
            let snippet = columnString(stmt, 9) ?? ""
            let bm25Score = -sqlite3_column_double(stmt, 10) // lower BM25 is better

            var tsRange: ClosedRange<Double>?
            if sqlite3_column_type(stmt, 7) != SQLITE_NULL && sqlite3_column_type(stmt, 8) != SQLITE_NULL {
                tsRange = sqlite3_column_double(stmt, 7)...sqlite3_column_double(stmt, 8)
            }

            results.append(SearchResultItem(
                documentID: docID,
                documentTitle: title,
                documentType: docType,
                pageIndex: pageIndex,
                snippet: snippet,
                sourceType: source,
                confidence: confidence,
                rankScore: bm25Score,
                timestampRangeSeconds: tsRange
            ))
            if results.count >= limit { break }
        }
        return results
    }

    /// Cosine similarity vector search (sqlite-vec compatible protocol surface).
    public func vectorSearch(
        queryEmbedding: [Float],
        allowedDocumentIDs: Set<UUID>? = nil,
        excludeCloudRestricted: Bool = false,
        lockedVaultIDs: Set<UUID> = [],
        topK: Int = 10
    ) -> [SearchResultItem] {
        guard !queryEmbedding.isEmpty else { return [] }
        let sql = """
        SELECT m.doc_id, m.doc_title, m.doc_type, m.page_index, m.source_type,
               m.confidence, m.is_cloud_excluded, m.embedding, f.body
        FROM index_meta m
        JOIN chunks_fts f ON m.chunk_id = f.chunk_id
        WHERE m.embedding IS NOT NULL;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        var scored: [SearchResultItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let docIDStr = columnString(stmt, 0), let docID = UUID(uuidString: docIDStr) else { continue }
            if lockedVaultIDs.contains(docID) { continue }
            if let allowed = allowedDocumentIDs, !allowed.contains(docID) { continue }
            if excludeCloudRestricted && sqlite3_column_int(stmt, 6) != 0 { continue }
            guard let blobPtr = sqlite3_column_blob(stmt, 7) else { continue }
            let byteCount = Int(sqlite3_column_bytes(stmt, 7))
            let floatCount = byteCount / MemoryLayout<Float>.size
            guard floatCount == queryEmbedding.count else { continue }

            var vec = [Float](repeating: 0, count: floatCount)
            _ = vec.withUnsafeMutableBytes { memcpy($0.baseAddress!, blobPtr, byteCount) }
            let sim = Self.cosineSimilarity(queryEmbedding, vec)
            let body = columnString(stmt, 8) ?? ""
            scored.append(SearchResultItem(
                documentID: docID,
                documentTitle: columnString(stmt, 1) ?? "Untitled",
                documentType: DocumentType(rawValue: columnString(stmt, 2) ?? "") ?? .notebook,
                pageIndex: Int(sqlite3_column_int(stmt, 3)),
                snippet: String(body.prefix(240)),
                sourceType: SearchSourceType(rawValue: columnString(stmt, 4) ?? "") ?? .typed,
                confidence: sqlite3_column_double(stmt, 5),
                rankScore: Double(sim)
            ))
        }
        return Array(scored.sorted { $0.rankScore > $1.rankScore }.prefix(topK))
    }

    public func indexedDocumentCount() -> Int {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(DISTINCT doc_id) FROM index_meta;", -1, &stmt, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? Int(sqlite3_column_int(stmt, 0)) : 0
    }

    public func containsDocument(_ documentID: UUID) -> Bool {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM index_meta WHERE doc_id = ? LIMIT 1;", -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, documentID.uuidString, -1, transient)
        return sqlite3_step(stmt) == SQLITE_ROW
    }

    private func sanitizeFTSQuery(_ raw: String) -> String {
        let tokens = raw
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return tokens.map { "\($0)*" }.joined(separator: " ")
    }

    private func columnString(_ stmt: OpaquePointer?, _ idx: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, idx) else { return nil }
        return String(cString: c)
    }

    public static func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count && !a.isEmpty else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in 0..<a.count {
            dot += a[i] * b[i]
            na += a[i] * a[i]
            nb += b[i] * b[i]
        }
        let denom = sqrt(na) * sqrt(nb)
        return denom > 1e-8 ? dot / denom : 0
    }
}
