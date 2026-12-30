import Foundation
import os
#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
import ImageIO
import UniformTypeIdentifiers
#endif

// MARK: - Zip-Slip & Path Traversal Guard

public enum ZipSlipError: Swift.Error, Sendable, Equatable {
    case invalidPath(String)
    case escapesDestination(String)
    case oversizedArchive(Int64)
}

public enum ZipSlipValidator {
    public static let defaultMaxEntryBytes: Int64 = 512 * 1024 * 1024 // 512 MB

    public static func validatedDestination(
        entryRelativePath: String,
        inside rootDirectory: URL,
        declaredSizeBytes: Int64 = 0,
        maxEntryBytes: Int64 = defaultMaxEntryBytes
    ) throws -> URL {
        guard declaredSizeBytes >= 0 && declaredSizeBytes <= maxEntryBytes else {
            throw ZipSlipError.oversizedArchive(declaredSizeBytes)
        }
        guard !entryRelativePath.isEmpty,
              !entryRelativePath.contains("\0"),
              !entryRelativePath.hasPrefix("/"),
              !entryRelativePath.hasPrefix("\\"),
              !entryRelativePath.contains("..") else {
            throw ZipSlipError.invalidPath(entryRelativePath)
        }
        let normalizedRoot = rootDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = normalizedRoot.appendingPathComponent(entryRelativePath).standardizedFileURL
        let rootPrefix = normalizedRoot.path.hasSuffix("/") ? normalizedRoot.path : normalizedRoot.path + "/"
        guard candidate.path.hasPrefix(rootPrefix) || candidate.path == normalizedRoot.path else {
            throw ZipSlipError.escapesDestination(entryRelativePath)
        }
        return candidate
    }
}

// MARK: - SSRF Egress Allowlist (URL Clipper & Email-to-App, ST-23)

public enum SSRFValidationError: Swift.Error, Sendable, Equatable {
    case disallowedScheme(String)
    case disallowedPort(Int)
    case missingHost
    case blockedPrivateOrMetadataHost(String)
    case redirectLimitExceeded
}

public enum SSRFValidator {
    private static let allowedSchemes: Set<String> = ["https", "http"]
    private static let allowedPorts: Set<Int> = [80, 443]
    private static let blockedHostnames: Set<String> = [
        "localhost",
        "localhost.localdomain",
        "metadata.google.internal",
        "metadata.goog",
        "instance-data",
    ]

    public static func validate(url: URL, requireHTTPS: Bool = true) throws {
        guard let scheme = url.scheme?.lowercased(), allowedSchemes.contains(scheme) else {
            throw SSRFValidationError.disallowedScheme(url.scheme ?? "none")
        }
        if requireHTTPS && scheme != "https" {
            throw SSRFValidationError.disallowedScheme(scheme)
        }
        if let port = url.port, !allowedPorts.contains(port) {
            throw SSRFValidationError.disallowedPort(port)
        }
        guard let host = url.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]")),
              !host.isEmpty else {
            throw SSRFValidationError.missingHost
        }
        if blockedHostnames.contains(host) || host.hasSuffix(".local") || host.hasSuffix(".internal") {
            throw SSRFValidationError.blockedPrivateOrMetadataHost(host)
        }
        if isBlockedIPv4Literal(host) || isBlockedIPv6Literal(host) {
            throw SSRFValidationError.blockedPrivateOrMetadataHost(host)
        }
    }

    public static func isBlockedIPv4Literal(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        var octets: [Int] = []
        for p in parts {
            guard let n = Int(p), (0...255).contains(n) else { return false }
            octets.append(n)
        }
        let a = octets[0], b = octets[1]
        if a == 0 { return true }                         // 0.0.0.0/8 unspecified
        if a == 10 { return true }                        // 10.0.0.0/8 RFC 1918
        if a == 127 { return true }                       // 127.0.0.0/8 loopback
        if a == 169 && b == 254 { return true }           // 169.254.0.0/16 link-local & cloud metadata
        if a == 172 && (16...31).contains(b) { return true } // 172.16.0.0/12 RFC 1918
        if a == 192 && b == 168 { return true }           // 192.168.0.0/16 RFC 1918
        if a == 100 && (64...127).contains(b) { return true } // 100.64.0.0/10 CGNAT
        if a >= 224 { return true }                       // Multicast / reserved
        return false
    }

    public static func isBlockedIPv6Literal(_ host: String) -> Bool {
        let h = host.lowercased()
        guard h.contains(":") else { return false }
        if h == "::1" || h == "::" || h == "0:0:0:0:0:0:0:1" || h == "0:0:0:0:0:0:0:0" { return true }
        if h.hasPrefix("fe8") || h.hasPrefix("fe9") || h.hasPrefix("fea") || h.hasPrefix("feb") { return true } // fe80::/10
        if h.hasPrefix("fc") || h.hasPrefix("fd") { return true } // fc00::/7 ULA
        if h.hasPrefix("ff") { return true } // multicast
        if h.hasPrefix("::ffff:") {
            let mapped = String(h.dropFirst("::ffff:".count))
            return isBlockedIPv4Literal(mapped)
        }
        return false
    }
}

// MARK: - HTML Sanitizer (Web Clipper, strips scripts/iframes/trackers)

public enum HTMLSanitizer {
    public static func sanitizeToPlainText(_ html: String) -> String {
        var result = html
        let dangerousTags = [
            "<script\\b[^>]*>[\\s\\S]*?</script>",
            "<style\\b[^>]*>[\\s\\S]*?</style>",
            "<iframe\\b[^>]*>[\\s\\S]*?</iframe>",
            "<object\\b[^>]*>[\\s\\S]*?</object>",
            "<embed\\b[^>]*>",
            "<noscript\\b[^>]*>[\\s\\S]*?</noscript>",
            "<img\\b[^>]*(?:width=['\"]?1['\"]?|height=['\"]?1['\"]?)[^>]*>",
            "\\son[a-z]+\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)",
            "javascript\\s*:",
        ]
        for pattern in dangerousTags {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: " ")
            }
        }
        // Preserve basic block breaks
        result = result.replacingOccurrences(of: "(?i)<(br|/p|/div|/h[1-6]|/li)[^>]*>", with: "\n", options: .regularExpression)
        // Strip remaining tags
        result = result.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        // Decode common HTML entities
        result = result
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        // Collapse excessive whitespace
        let lines = result.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n\n")
    }
}

// MARK: - Local PII Scrubber (Before Outbound Cloud AI Calls)

public enum PIIScrubber {
    public struct Result: Sendable, Equatable {
        public let sanitized: String
        public let redactionCount: Int

        public init(sanitized: String, redactionCount: Int) {
            self.sanitized = sanitized
            self.redactionCount = redactionCount
        }
    }

    private static let patterns: [(pattern: String, replacement: String)] = [
        // API keys / secrets
        ("\\b(?:sk-ant-|sk-|AIza)[A-Za-z0-9_\\-]{16,}\\b", "[REDACTED_KEY]"),
        // Emails
        ("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "[REDACTED_EMAIL]"),
        // SSN-style IDs
        ("\\b\\d{3}-\\d{2}-\\d{4}\\b", "[REDACTED_ID]"),
        // Credit-card-like 13–19 digit sequences
        ("\\b(?:\\d[ -]?){13,19}\\b", "[REDACTED_CARD]"),
        // Phone numbers
        ("\\+?\\d{1,3}[\\s.-]?\\(?\\d{3}\\)?[\\s.-]?\\d{3}[\\s.-]?\\d{4}\\b", "[REDACTED_PHONE]"),
    ]

    public static func scrub(_ text: String) -> Result {
        var out = text
        var count = 0
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let range = NSRange(out.startIndex..., in: out)
                let matches = regex.numberOfMatches(in: out, options: [], range: range)
                if matches > 0 {
                    count += matches
                    out = regex.stringByReplacingMatches(in: out, options: [], range: range, withTemplate: replacement)
                }
            }
        }
        return Result(sanitized: out, redactionCount: count)
    }
}

// MARK: - EXIF / GPS / XMP Metadata Stripper (ST-21)

public enum EXIFMetadataStripper {
    public enum Format: Sendable {
        case png
        case jpeg(quality: Double)
    }

    public static func strip(imageData: Data, format: Format = .png) -> Data? {
        #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let mutable = NSMutableData()
        let uti: CFString
        var properties: [CFString: Any] = [:]
        switch format {
        case .png:
            uti = UTType.png.identifier as CFString
        case .jpeg(let quality):
            uti = UTType.jpeg.identifier as CFString
            properties[kCGImageDestinationLossyCompressionQuality] = min(max(quality, 0.1), 1.0)
        }
        guard let dest = CGImageDestinationCreateWithData(mutable, uti, 1, nil) else {
            return nil
        }
        // Only write clean pixel data with zero EXIF / GPS / TIFF / IPTC / XMP dictionaries.
        properties[kCGImagePropertyExifDictionary] = kCFNull
        properties[kCGImagePropertyGPSDictionary] = kCFNull
        properties[kCGImagePropertyTIFFDictionary] = kCFNull
        properties[kCGImagePropertyIPTCDictionary] = kCFNull
        CGImageDestinationAddImage(dest, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutable as Data
        #else
        return imageData
        #endif
    }

    public static func hasSensitiveMetadata(imageData: Data) -> Bool {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return false
        }
        if props[kCGImagePropertyGPSDictionary] != nil { return true }
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any], !exif.isEmpty { return true }
        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
           tiff[kCGImagePropertyTIFFModel] != nil || tiff[kCGImagePropertyTIFFMake] != nil {
            return true
        }
        return false
        #else
        return false
        #endif
    }
}

// MARK: - File Protection & Backup Exclusion

public enum FileProtectionHelper {
    public static func protectComplete(at url: URL) {
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: url.path
        )
        #endif
    }

    public static func excludeFromBackup(at url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    public static func isExcludedFromBackup(at url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) ?? false
    }
}

// MARK: - PII-Redacted Structured Logger

public enum RedactedLogger {
    private static let logger = Logger(subsystem: "com.notefold.app", category: "runtime")

    public static func info(_ event: String, metadata: [String: String] = [:]) {
        let safeMeta = metadata.map { "\($0.key)=\(sanitizeValue($0.value))" }.sorted().joined(separator: " ")
        logger.info("\(event, privacy: .public) \(safeMeta, privacy: .public)")
    }

    public static func error(_ event: String, code: String) {
        logger.error("\(event, privacy: .public) code=\(code, privacy: .public)")
    }

    private static func sanitizeValue(_ val: String) -> String {
        PIIScrubber.scrub(val).sanitized
    }
}
