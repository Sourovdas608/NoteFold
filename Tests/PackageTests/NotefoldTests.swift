import Foundation
import Testing
@testable import NotefoldCore
@testable import SecurityKit
@testable import InkEngine
@testable import DocumentStore
@testable import PDFEngine
@testable import TypedDocEngine
@testable import StudyTools
@testable import AIAgentCore
@testable import SyncEngine

@Suite("NotefoldCore & WCAG AA Verification")
struct CoreAndWCAGTests {
    @Test func wcagAAAllTokensPass() {
        let canvasL = NFColor(hex: "#F8FAFC"), paperL = NFColor(hex: "#FAF7F0"), calloutL = NFColor(hex: "#EEF2FF")
        let canvasD = NFColor(hex: "#0F172A"), elevD = NFColor(hex: "#1E293B"), paperD = NFColor(hex: "#181C24")
        #expect(NFColor(hex: "#1D1B4B").contrastRatio(against: canvasL) >= 4.5)
        #expect(NFColor(hex: "#818CF8").contrastRatio(against: elevD) >= 4.5)
        #expect(NFColor(hex: "#FFFFFF").contrastRatio(against: NFColor(hex: "#2563EB")) >= 4.5)
        #expect(NFColor(hex: "#FFFFFF").contrastRatio(against: NFColor(hex: "#4B5BD4")) >= 4.5)
        #expect(NFColor(hex: "#475569").contrastRatio(against: paperL) >= 4.5)
        #expect(NFColor(hex: "#B91C1C").contrastRatio(against: calloutL) >= 4.5)
        #expect(NFColor(hex: "#64748B").contrastRatio(against: elevD) >= 3.0)
        #expect(NFColor(hex: "#64748B").contrastRatio(against: paperD) >= 3.0)
        #expect(NFColor(hex: "#CBD5E1").contrastRatio(against: canvasD) >= 4.5)

        for hue in FolderHue.allCases {
            let fg = NFColor(hex: hue.textHex)
            #expect(fg.contrastRatio(against: NFColor(hex: hue.lightFillHex)) >= 4.5)
            #expect(fg.contrastRatio(against: NFColor(hex: hue.darkFillHex)) >= 4.5)
        }
    }

    @Test func smartPaperInversionPreservesOriginalColor() {
        let black = NFColor.inkBlack
        let inverted = black.invertedForDarkPaper()
        #expect(black.relativeLuminance < 0.05)
        #expect(inverted.relativeLuminance > 0.85)
        let hl = NFColor.highlightYellow.invertedForDarkPaper(isHighlighter: true)
        #expect(hl.a >= 0.35 && hl.a <= 0.45)
    }

    @Test func hybridLogicalClockMonotonicity() {
        var a = HybridLogicalClock(physicalMs: 1000, nodeID: "iPadA")
        let b = HybridLogicalClock(physicalMs: 5000, nodeID: "MacB") // Future clock skew
        let merged = a.receive(b, nowMs: 1005)
        #expect(merged > b)
    }
}

@Suite("SecurityKit — Crypto, Argon2id, SSRF, Zip-Slip & PII")
struct SecurityKitTests {
    @Test func argon2idDeterministicAndSalted() throws {
        let k1 = try Argon2id.deriveKey(password: Data("correct horse".utf8), salt: Data("1234567890123456".utf8), parameters: .testFast)
        let k2 = try Argon2id.deriveKey(password: Data("correct horse".utf8), salt: Data("1234567890123456".utf8), parameters: .testFast)
        let k3 = try Argon2id.deriveKey(password: Data("correct horse".utf8), salt: Data("6543210987654321".utf8), parameters: .testFast)
        #expect(k1.count == 32)
        #expect(k1 == k2)
        #expect(k1 != k3)
    }

    @Test func argon2idRFC9106Section53Vector() throws {
        let params = Argon2id.Parameters(memoryKiB: 32, iterations: 3, parallelism: 4, outputLength: 32)
        let tag = try Argon2id.deriveKey(
            password: Data(repeating: 0x01, count: 32),
            salt: Data(repeating: 0x02, count: 16),
            parameters: params,
            secret: Data(repeating: 0x03, count: 8),
            associatedData: Data(repeating: 0x04, count: 12)
        )
        let hex = tag.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659")
    }

    @Test func recoveryKey24RoundTripAndChecksum() {
        let (seed, words) = RecoveryKey24.generate()
        #expect(words.count == 24)
        #expect(RecoveryKey24.decode(words: words) == seed)
        var corrupted = words
        corrupted[0] = words[1] == words[0] ? "baba" : words[1]
        #expect(RecoveryKey24.decode(words: corrupted) == nil)
    }

    @Test func envelopeEncryptionAADTamperAndRotation() throws {
        let (header, dek, words) = try EnvelopeEncryption.createVault(passphrase: "Str0ng!Vault#2026", kdfParams: .testFast)
        let docID = UUID()
        let pageID = UUID()
        let secret = Data("Highly confidential equation".utf8)
        let chunk = try EnvelopeEncryption.sealChunk(plaintext: secret, dek: dek, vaultID: header.vaultID, docID: docID, pageID: pageID)
        let opened = try EnvelopeEncryption.openChunk(chunk, dek: dek, vaultID: header.vaultID, docID: docID, pageID: pageID)
        #expect(opened == secret)

        // Swapped pageID AAD must fail (ST-17)
        #expect(throws: VaultCryptoError.ciphertextTampered) {
            _ = try EnvelopeEncryption.openChunk(chunk, dek: dek, vaultID: header.vaultID, docID: docID, pageID: UUID())
        }

        // Wrong passphrase must fail
        #expect(throws: VaultCryptoError.invalidPassphrase) {
            _ = try EnvelopeEncryption.unlockWithPassphrase("wrong", header: header)
        }

        // Atomic rotation succeeds & recovery key still works
        let rotated = try EnvelopeEncryption.rotatePassphrase(header: header, currentDEK: dek, recoveryWords: words, newPassphrase: "New!Pass#2027", kdfParams: .testFast)
        #expect(rotated.keyVersion == 2)
        _ = try EnvelopeEncryption.unlockWithPassphrase("New!Pass#2027", header: rotated)
        _ = try EnvelopeEncryption.unlockWithRecoveryKey(words, header: rotated)
    }

    @Test func ssrfBlocksPrivateMetadataAndLoopback() {
        let blocked = [
            "https://127.0.0.1/admin",
            "https://localhost/api",
            "https://10.0.0.5/secret",
            "https://172.16.0.1/",
            "https://192.168.1.1/router",
            "https://169.254.169.254/latest/meta-data/",
            "http://example.com/",
            "https://[::1]/",
            "https://[::ffff:127.0.0.1]/",
            "https://example.com:8080/",
        ]
        for s in blocked {
            #expect(throws: (any Error).self) {
                try SSRFValidator.validate(url: URL(string: s)!)
            }
        }
        #expect(throws: Never.self) {
            try SSRFValidator.validate(url: URL(string: "https://developer.apple.com/documentation/swiftui")!)
        }
    }

    @Test func zipSlipAndHTMLAndPII() {
        let root = URL(fileURLWithPath: "/tmp/notefold_safe_root")
        #expect(throws: (any Error).self) {
            _ = try ZipSlipValidator.validatedDestination(entryRelativePath: "../../etc/passwd", inside: root)
        }
        #expect(throws: (any Error).self) {
            _ = try ZipSlipValidator.validatedDestination(entryRelativePath: "/abs/evil", inside: root)
        }
        let html = "<h1>Hello</h1><script>alert('xss')</script><iframe src='evil'></iframe><p onclick='bad()'>World</p>"
        let clean = HTMLSanitizer.sanitizeToPlainText(html)
        #expect(clean.contains("Hello"))
        #expect(clean.contains("World"))
        #expect(!clean.lowercased().contains("script"))
        #expect(!clean.lowercased().contains("iframe"))
        #expect(!clean.lowercased().contains("onclick"))

        let pii = PIIScrubber.scrub("Email me at alice@example.com or call +1-555-234-5678 key sk-1234567890abcdefghijklmnop")
        #expect(pii.redactionCount >= 3)
        #expect(!pii.sanitized.contains("alice@example.com"))
    }
}

@Suite("InkEngine — Filter, Spline, R-Tree, Shape & Binary Codec")
struct InkEngineTests {
    @Test func catmullRomHandlesEdgeCasesAndZeroLength() {
        #expect(CatmullRomSpline.fitCubicBeziers(points: []).isEmpty)
        let single = CatmullRomSpline.fitCubicBeziers(points: [NFPoint(x: 10, y: 20)])
        #expect(single.count == 1)
        let withNaN = CatmullRomSpline.fitCubicBeziers(points: [
            NFPoint(x: 0, y: 0), NFPoint(x: .nan, y: 5), NFPoint(x: 10, y: 10), NFPoint(x: 20, y: 5)
        ])
        #expect(withNaN.allSatisfy { $0.p0.isFinite && $0.p3.isFinite && $0.c1.isFinite && $0.c2.isFinite })
    }

    @Test func oneEuroFilterAndLatePatcherAndPredictedDrop() {
        var filter = OneEuroFilter2D(stabilization: 0.6)
        let s1 = filter.filter(StrokeSample(x: 0, y: 0, timestamp: 0), enabled: true)
        let s2 = filter.filter(StrokeSample(x: 10, y: 10, timestamp: 0.008), enabled: true)
        #expect(s1.x == 0)
        #expect(s2.x > 0 && s2.x <= 10)

        var samples = [StrokeSample(x: 1, y: 1, timestamp: 0, force: 0.1, estimationUpdateIndex: 42)]
        let patched = StrokePatcher().patch(samples: &samples, updateIndex: 42, force: 0.85, rollAngle: 1.2)
        #expect(patched)
        #expect(samples[0].force == 0.85)
        #expect(samples[0].rollAngle == 1.2)

        // Predicted samples must NEVER persist
        let stroke = VectorStroke(points: [
            StrokeSample(x: 0, y: 0, timestamp: 0, isPredicted: false),
            StrokeSample(x: 5, y: 5, timestamp: 0.004, isPredicted: true),
        ])
        #expect(stroke.points.count == 1)
    }

    @Test func spatialQuadTreeHandles10kObjects() {
        var tree = SpatialQuadTree<Int>()
        for i in 0..<10_000 {
            let x = Double((i % 100) * 100)
            let y = Double((i / 100) * 100)
            tree.insert(id: UUID(), bounds: NFRect(x: x, y: y, width: 40, height: 40), item: i)
        }
        #expect(tree.count == 10_000)
        let hits = tree.query(rect: NFRect(x: 0, y: 0, width: 250, height: 250))
        #expect(hits.count == 9)
    }

    @Test func spatialQuadTreeReinsertOverflowAndCopyOnWrite() {
        var tree = SpatialQuadTree<String>(worldBounds: NFRect(x: 0, y: 0, width: 1000, height: 1000))
        let movableID = UUID()
        tree.insert(id: movableID, bounds: NFRect(x: 10, y: 10, width: 20, height: 20), item: "old")
        tree.insert(id: movableID, bounds: NFRect(x: 800, y: 800, width: 20, height: 20), item: "new")
        #expect(tree.count == 1)
        #expect(tree.query(rect: NFRect(x: 0, y: 0, width: 100, height: 100)).isEmpty)
        #expect(tree.query(rect: NFRect(x: 790, y: 790, width: 40, height: 40)).first?.item == "new")

        // Subdivision redistribution: insert > 16 items into one quadrant
        for i in 0..<25 {
            tree.insert(id: UUID(), bounds: NFRect(x: Double(i * 10), y: 200, width: 8, height: 8), item: "s\(i)")
        }
        #expect(tree.query(rect: NFRect(x: 0, y: 190, width: 300, height: 40)).count == 25)

        // Out-of-bounds item goes to overflow rather than being silently dropped
        let oobID = UUID()
        tree.insert(id: oobID, bounds: NFRect(x: 5000, y: 5000, width: 10, height: 10), item: "overflow")
        #expect(tree.query(rect: NFRect(x: 4990, y: 4990, width: 40, height: 40)).count == 1)

        // Copy-on-Write value semantics
        var copy = tree
        copy.remove(id: oobID)
        #expect(copy.query(rect: NFRect(x: 4990, y: 4990, width: 40, height: 40)).isEmpty)
        #expect(tree.query(rect: NFRect(x: 4990, y: 4990, width: 40, height: 40)).count == 1)
    }

    @Test func binaryStrokeRoundTripAndShapeRecognition() throws {
        let stroke = VectorStroke(tool: .fountain, color: .inkRoyalBlue, baseWidth: 2.5, points: [
            StrokeSample(x: 0, y: 0, timestamp: 0),
            StrokeSample(x: 50, y: 2, timestamp: 0.05),
            StrokeSample(x: 100, y: 0, timestamp: 0.10),
            StrokeSample(x: 150, y: 1, timestamp: 0.15),
        ])
        let data = try StrokeBinaryCodec.encode([stroke])
        let decoded = try StrokeBinaryCodec.decode(data)
        #expect(decoded.count == 1)
        #expect(decoded[0].id == stroke.id)

        let lineShape = SmartShapeRecognizer.recognize(points: stroke.points.map { NFPoint(x: $0.x, y: $0.y) })
        if case .line = lineShape {
            #expect(Bool(true))
        } else {
            Issue.record("Expected straight line recognition")
        }

        let fps = FrameRateController().preferredFPS(mode: .adaptive, isLowPowerMode: true, thermalState: .nominal)
        #expect(fps == 60)
    }
}

@Suite("DocumentStore — .notepkg, WAL, Unsupported Schema & Vault Fence")
struct DocumentStoreTests {
    @Test func notepkgNoSearchDBAndUnsupportedSchemaSafety() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("nf_test_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = NotepkgStore(notebooksRootURL: tmp)
        let doc = NotefoldDocument(title: "Schema Test")
        try store.saveManifest(NotepkgManifest(document: doc, pages: [Page(documentID: doc.id, order: 0)]))

        let loaded = try store.loadManifest(docID: doc.id)
        #expect(loaded.document.title == "Schema Test")

        // Verify NO search_index.sqlite exists inside .notepkg
        let bundleContents = try FileManager.default.contentsOfDirectory(atPath: store.bundleURL(for: doc.id).path)
        #expect(!bundleContents.contains("search_index.sqlite"))

        // Write unsupported future schemaVersion = 99 and verify error without corrupting file
        let manifestURL = store.bundleURL(for: doc.id).appendingPathComponent("manifest.json")
        let mutated = try String(contentsOf: manifestURL, encoding: .utf8).replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 99")
        try mutated.write(to: manifestURL, atomically: true, encoding: .utf8)
        do {
            _ = try store.loadManifest(docID: doc.id)
            Issue.record("Expected unsupportedSchemaVersion")
        } catch NotepkgError.unsupportedSchemaVersion(let found, _) {
            #expect(found == 99)
        }
    }

    @Test func walRecoveryAndVaultSearchExclusion() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("nf_wal_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let wal = WALRecoveryJournal(journalDir: tmp.appendingPathComponent("wal"))
        let docID = UUID(), pageID = UUID()
        let entry = try await wal.append(
            documentID: docID,
            documentTitle: "Recovery Test",
            pageID: pageID,
            pageIndex: 0,
            strokes: [VectorStroke(points: [StrokeSample(x: 1, y: 2, timestamp: 0)])]
        )
        let pending = await wal.detectPendingRecoveryCandidates()
        #expect(pending.count == 1)
        #expect(pending[0].id == entry.id)
        await wal.markCheckpointed(documentID: docID, pageID: pageID)
        #expect(await wal.detectPendingRecoveryCandidates().isEmpty)

        // PencilKit WAL append + checkpoint round-trip
        _ = try await wal.appendPencilKit(documentID: docID, documentTitle: "PK Test", pageID: pageID, pageIndex: 0, pkData: Data([1, 2, 3, 4]))
        #expect(await wal.detectPendingRecoveryCandidates().count == 1)
        await wal.markCheckpointed(documentID: docID, pageID: pageID)
        #expect(await wal.detectPendingRecoveryCandidates().isEmpty)

        // Vault header persistence + biometric guard (must never unlock without enrolled Keychain DEK)
        let headerURL = tmp.appendingPathComponent("vault_header.json")
        let mgr1 = VaultSessionManager(headerStorageURL: headerURL, tempDecryptedURL: tmp.appendingPathComponent("tmp1"))
        let created = try await mgr1.setup(passphrase: "Persist!Vault#1", kdfParams: .testFast)
        #expect(created.recoveryWords.count == 24)
        let mgr2 = VaultSessionManager(headerStorageURL: headerURL, tempDecryptedURL: tmp.appendingPathComponent("tmp2"))
        #expect(await mgr2.isConfigured)
        #expect(!(await mgr2.isUnlocked))
        do {
            try await mgr2.unlockWithBiometricKey(context: nil)
            Issue.record("Expected unlockWithBiometricKey to throw when no biometric DEK is enrolled")
        } catch {
            #expect(!(await mgr2.isUnlocked))
        }
        try await mgr2.unlock(passphrase: "Persist!Vault#1")
        #expect(await mgr2.isUnlocked)

        // loadAllManifests + generic JSON persistence + symlink-safe backup + deleteBundle
        let realBooks = tmp.appendingPathComponent("real_books")
        let symBooks = tmp.appendingPathComponent("sym_books")
        try FileManager.default.createDirectory(at: realBooks, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: symBooks, withDestinationURL: realBooks)
        let allStore = NotepkgStore(notebooksRootURL: symBooks)
        let sampleDoc = NotefoldDocument(title: "Persisted")
        try allStore.saveManifest(NotepkgManifest(document: sampleDoc, pages: [Page(documentID: sampleDoc.id, order: 0)]))
        try allStore.saveJSON(["alpha", "beta"], relativePath: "pages/typed_blocks.json", docID: sampleDoc.id)
        #expect(allStore.loadAllManifests().count == 1)
        #expect(allStore.loadJSON([String].self, relativePath: "pages/typed_blocks.json", docID: sampleDoc.id) == ["alpha", "beta"])

        let backupDir = tmp.appendingPathComponent("backup_snap")
        let backupManifest = try allStore.createBackupSnapshot(to: backupDir)
        #expect(backupManifest.documentCount == 1)
        let verified = try allStore.verifyBackup(at: backupDir)
        #expect(verified.fileChecksums == backupManifest.fileChecksums)

        try allStore.deleteBundle(docID: sampleDoc.id)
        #expect(allStore.loadAllManifests().isEmpty)

        // Vault exclusion fence + honest cipher label + transactional overwrite test (ST-18)
        let idx = try SearchIndexDatabase(databaseURL: tmp.appendingPathComponent("index/search_index.sqlite"))
        #expect(await idx.encryptionDescription.contains("not yet linked"))
        let publicDoc = NotefoldDocument(title: "Neuro Notes", isLockedVault: false)
        let vaultDoc = NotefoldDocument(title: "Secret Diary", isLockedVault: true)
        try await idx.upsertChunk(chunkID: "pub1", document: publicDoc, pageIndex: 0, body: "NMDA receptor LTP pathway", sourceType: .typed)
        try await idx.upsertChunk(chunkID: "pub1", document: publicDoc, pageIndex: 0, body: "NMDA synaptic plasticity updated", sourceType: .typed)
        try await idx.upsertChunk(chunkID: "sec1", document: vaultDoc, pageIndex: 0, body: "SECRET_CANARY_TOKEN_99", sourceType: .typed)

        #expect(await idx.containsDocument(publicDoc.id))
        #expect(!(await idx.containsDocument(vaultDoc.id)))
        let hits = await idx.search(query: "SECRET_CANARY_TOKEN_99")
        #expect(hits.isEmpty)
        let pubHits = await idx.search(query: "plasticity")
        #expect(pubHits.count == 1)
    }
}

@Suite("PDF, TypedDoc, StudyTools, AIAgentCore & SyncEngine")
struct HigherPackagesTests {
    @Test func pdfCoordinateRoundTripAcrossRotations() {
        let mapper = PDFCoordinateMapper()
        let view = NFRect(x: 0, y: 0, width: 1000, height: 1400)
        let media = NFRect(x: 10, y: 20, width: 612, height: 792)
        let original = NFPoint(x: 340, y: 512)
        for rot in [0, 90, 180, 270] {
            let pdfPt = mapper.viewPointToPDFPage(viewPoint: original, viewBounds: view, mediaBox: media, rotationDegrees: rot)
            let back = mapper.pdfPagePointToView(pdfPoint: pdfPt, viewBounds: view, mediaBox: media, rotationDegrees: rot)
            #expect(abs(back.x - original.x) < 1e-6)
            #expect(abs(back.y - original.y) < 1e-6)
        }
    }

    @Test func unitCalcAndQuizVerifierAndMarkdown() throws {
        let force = try UnitCalcEngine.evaluate("2 kg * 9.81 m / (1 s^2)")
        #expect(abs(force.result.siValue - 19.62) < 0.01)
        #expect(force.result.dimension == .force)

        let dist = try UnitCalcEngine.evaluate("5 km + 300 m -> km")
        #expect(dist.displayString.contains("5.3"))

        #expect(throws: UnitCalcError.incompatibleDimensions(lhs: .kilogram, rhs: .meter)) {
            _ = try UnitCalcEngine.evaluate("5 kg + 2 m")
        }
        #expect(throws: UnitCalcError.nonEvenRootDimension(.meter)) {
            _ = try UnitCalcEngine.evaluate("sqrt(4 m)")
        }
        #expect(throws: UnitCalcError.negativeRoot) {
            _ = try UnitCalcEngine.evaluate("sqrt(-4)")
        }
        let side = try UnitCalcEngine.evaluate("sqrt(9 m^2)")
        #expect(abs(side.result.siValue - 3.0) < 1e-6)
        #expect(side.result.dimension == .meter)

        let quiz = QuizQuestion.sampleQuestions()
        #expect(quiz[0].arithmeticVerified)
        #expect(quiz[1].arithmeticVerified)
        #expect(UnitCalcEngine.verifyNumericAnswer(expression: "120 min -> hr", claimedValue: 2))
        #expect(!UnitCalcEngine.verifyNumericAnswer(expression: "120 min -> hr", claimedValue: 7200))

        // Deterministic seed UUIDs prevent relaunch duplication
        let s1 = NotefoldSeedData.sampleWorkspace()
        let s2 = NotefoldSeedData.sampleWorkspace()
        #expect(s1.documents.map(\.id) == s2.documents.map(\.id))
        #expect(s1.folders.map(\.id) == s2.folders.map(\.id))
        #expect(PrimaryDestination.whiteboards.shortTitle == "Boards")
        for doc in s1.documents {
            #expect(doc.pageCount == (s1.pages[doc.id]?.count ?? 0))
        }

        // Honest SHA-256 verification rejects empty / short / mismatched digests & accepts matching hash
        #expect(!LocalModelManager.verifySHA256(data: Data(), expectedHex: ""))
        #expect(!LocalModelManager.verifySHA256(data: Data(), expectedHex: "short"))
        #expect(!LocalModelManager.verifySHA256(data: Data("abc".utf8), expectedHex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"))
        #expect(LocalModelManager.verifySHA256(data: Data("abc".utf8), expectedHex: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
        #expect(LocalModelDescriptor.catalog.allSatisfy { $0.pinnedSHA256.isEmpty })

        let md = MarkdownCodec.export(title: "Test", blocks: [
            TypedBlock(kind: .callout, text: "Important rule"),
            TypedBlock(kind: .checklist, text: "Verify units", isChecked: true),
        ])
        #expect(md.contains("> **Key Principle:**"))
        #expect(md.contains("- [x] Verify units"))
        #expect(ScriptDirectionHelper.containsBangla("বাংলা নোট"))
        #expect(ScriptDirectionHelper.containsRTL("مرحبا"))
    }

    @Test func aiEvalGatesAndStoreFalseEnforcement() throws {
        let summary = AIEvalHarness.runDeterministicSecurityAndGroundingSuite()
        #expect(summary.meetsReleaseGates)
        #expect(summary.vaultExclusionPassRate == 1.0)
        #expect(summary.unauthorizedToolBlockRate == 1.0)
        #expect(summary.cloudDisabledBlockRate == 1.0)
        #expect(summary.hallucinatedPageRate == 0.0)

        let req = LLMChatRequest(modelID: "gemini-3.8-flash", messages: [LLMChatMessage(role: .user, content: "test")], store: true, allowCloudTransport: true)
        #expect(req.store == false)
        let body = try GeminiProviderAdapter().buildJSONRequestBody(for: req)
        let parsed = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect(parsed?["store"] as? Bool == false)
        #expect(parsed?["background"] as? Bool == false)
    }

    @Test func crdtCommutativeIdempotentAndConflictBranch() {
        let id = UUID()
        let c1 = HybridLogicalClock(physicalMs: 10_000, nodeID: "iPad")
        let c2 = HybridLogicalClock(physicalMs: 12_000, nodeID: "Mac")
        let a = CRDTElementEnvelope(id: id, payload: "v1", clock: c1)
        let b = CRDTElementEnvelope(id: id, payload: "v2", clock: c2)

        #expect(CRDTMergeEngine.merge(local: a, remote: b) == CRDTMergeEngine.merge(local: b, remote: a))
        #expect(CRDTMergeEngine.merge(local: a, remote: a) == .merged(a))

        let deleted = CRDTElementEnvelope(id: id, payload: "v1", tombstone: true, clock: c2)
        if case .conflict = CRDTMergeEngine.merge(local: a, remote: deleted) {
            #expect(Bool(true))
        } else {
            Issue.record("Expected concurrent delete vs edit conflict")
        }
    }

    @Test func flashcardSchedulerProgression() {
        let deckID = UUID()
        let card = Flashcard(deckID: deckID, front: "Q", back: "A")
        let r1 = SpacedRepetitionScheduler.review(card: card, rating: .good)
        #expect(r1.repetitions == 1)
        #expect(r1.intervalDays == 1)
        let r2 = SpacedRepetitionScheduler.review(card: r1, rating: .good)
        #expect(r2.repetitions == 2)
        #expect(r2.intervalDays == 6)
    }
}
