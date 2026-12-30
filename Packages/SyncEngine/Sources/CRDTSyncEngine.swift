import Foundation
import NotefoldCore
import SecurityKit

// MARK: - Element-Level LWW CRDT Merge with HLC & Deletion Tombstones (ST-07 / ST-08)

public struct CRDTElementEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var payload: Payload
    public var tombstone: Bool
    public var clock: HybridLogicalClock

    public init(id: UUID, payload: Payload, tombstone: Bool = false, clock: HybridLogicalClock) {
        self.id = id
        self.payload = payload
        self.tombstone = tombstone
        self.clock = clock
    }
}

public enum CRDTMergeResult<Payload: Codable & Sendable & Equatable>: Sendable, Equatable {
    case merged(CRDTElementEnvelope<Payload>)
    case conflict(local: CRDTElementEnvelope<Payload>, remote: CRDTElementEnvelope<Payload>, reason: String)
}

public enum CRDTMergeEngine {
    /// Commutative & idempotent merge. Tombstones strictly prevent erased ink resurrection.
    /// Surfaces explicit conflict branch on concurrent delete-vs-edit with overlapping timestamps.
    public static func merge<T: Codable & Sendable & Equatable>(
        local: CRDTElementEnvelope<T>,
        remote: CRDTElementEnvelope<T>
    ) -> CRDTMergeResult<T> {
        if local == remote { return .merged(local) }
        // Concurrent delete vs edit within narrow window surfaces a labeled conflict instead of silent loss.
        if local.tombstone != remote.tombstone && abs(local.clock.physicalMs - remote.clock.physicalMs) < 5_000 {
            return .conflict(local: local, remote: remote, reason: "Delete vs. concurrent offline edit detected")
        }
        // Higher HLC wins deterministically regardless of merge ordering (commutative + idempotent).
        if remote.clock > local.clock {
            return .merged(remote)
        } else if local.clock > remote.clock {
            return .merged(local)
        }
        // Equal clock tie-break: tombstone or deterministic nodeID wins.
        if remote.tombstone != local.tombstone {
            return .merged(remote.tombstone ? remote : local)
        }
        return .merged(local.clock.nodeID >= remote.clock.nodeID ? local : remote)
    }
}

// MARK: - Collaboration Roles & Presence (Phase 5)

public enum CollaboratorRole: String, CaseIterable, Codable, Sendable {
    case owner = "Owner"
    case editor = "Editor"
    case commenter = "Commenter"
    case viewer = "Viewer"
}

public struct CollaboratorPresence: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let initials: String
    public let displayName: String
    public let role: CollaboratorRole
    public let hueHex: String

    public static let sampleCollaborators: [CollaboratorPresence] = [
        CollaboratorPresence(id: UUID(), initials: "AR", displayName: "Amina R.", role: .owner, hueHex: "#3E45A0"),
        CollaboratorPresence(id: UUID(), initials: "TK", displayName: "Tariq K.", role: .editor, hueHex: "#0E7490"),
        CollaboratorPresence(id: UUID(), initials: "SL", displayName: "Sara L.", role: .commenter, hueHex: "#6D28D9"),
    ]
}

// MARK: - SSRF-Protected Web Article Clipper (§2.5 / §7.5 / ST-23)

public struct ClippedArticle: Sendable, Equatable {
    public let sourceURL: URL
    public let sanitizedText: String
    public let clippedAt: Date
}

public enum WebArticleClipper {
    public static let maxResponseBytes = 2 * 1024 * 1024 // 2 MB cap
    public static let maxRedirects = 4

    public static func validateHopChain(_ urls: [URL]) throws {
        guard urls.count <= maxRedirects + 1 else {
            throw SSRFValidationError.redirectLimitExceeded
        }
        for url in urls {
            try SSRFValidator.validate(url: url, requireHTTPS: true)
        }
    }

    public static func sanitizeClippedHTML(_ html: String, sourceURL: URL) throws -> ClippedArticle {
        try SSRFValidator.validate(url: sourceURL, requireHTTPS: true)
        let clean = HTMLSanitizer.sanitizeToPlainText(html)
        return ClippedArticle(sourceURL: sourceURL, sanitizedText: clean, clippedAt: Date())
    }
}
