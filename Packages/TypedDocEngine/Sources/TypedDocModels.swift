import Foundation
import NotefoldCore

// MARK: - Block-Based Typed Text Document Models

public enum TypedBlockKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case heading1
    case heading2
    case heading3
    case paragraph
    case callout
    case bulletList
    case numberedList
    case checklist
    case table
    case code
    case latexMath
    case unitCalc
    case inlineSketch
    case divider

    public var id: String { rawValue }
}

public struct TypedBlock: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var kind: TypedBlockKind
    public var text: String
    public var isChecked: Bool
    public var tableRows: [[String]]
    public var language: String // For code blocks or script hint ("en", "bn", "ar")
    public var calloutTitle: String
    public var calcResultText: String?

    public init(
        id: UUID = UUID(),
        kind: TypedBlockKind,
        text: String = "",
        isChecked: Bool = false,
        tableRows: [[String]] = [],
        language: String = "en",
        calloutTitle: String = "Key Principle",
        calcResultText: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.tableRows = tableRows
        self.language = language
        self.calloutTitle = calloutTitle
        self.calcResultText = calcResultText
    }
}

public struct SlashCommandItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let command: String
    public let title: String
    public let subtitle: String
    public let systemImage: String
    public let blockKind: TypedBlockKind?

    public static let allCommands: [SlashCommandItem] = [
        SlashCommandItem(id: "table", command: "/table", title: "Data Table", subtitle: "Hairline table with Tab navigation", systemImage: "tablecells", blockKind: .table),
        SlashCommandItem(id: "math", command: "/math", title: "LaTeX Math Block", subtitle: "Inline or display equation", systemImage: "sum", blockKind: .latexMath),
        SlashCommandItem(id: "callout", command: "/callout", title: "Callout Box", subtitle: "Highlighted key principle", systemImage: "info.square", blockKind: .callout),
        SlashCommandItem(id: "sketch", command: "/sketch", title: "Inline Sketch", subtitle: "Freehand Apple Pencil block", systemImage: "scribble", blockKind: .inlineSketch),
        SlashCommandItem(id: "checklist", command: "/checklist", title: "Checklist", subtitle: "Actionable task item", systemImage: "checklist", blockKind: .checklist),
        SlashCommandItem(id: "calc", command: "/calc", title: "Unit Calculation", subtitle: "Deterministic unit-aware math", systemImage: "function", blockKind: .unitCalc),
        SlashCommandItem(id: "code", command: "/code", title: "Code Block", subtitle: "Monospaced snippet", systemImage: "chevron.left.forwardslash.chevron.right", blockKind: .code),
        SlashCommandItem(id: "ai", command: "/ai", title: "AI Writing Assist", subtitle: "Draft, polish, or summarize", systemImage: "sparkles", blockKind: nil),
    ]

    public static func filter(query: String) -> [SlashCommandItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "/", with: "")
        guard !q.isEmpty else { return allCommands }
        return allCommands.filter {
            $0.command.lowercased().contains(q) || $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }
    }
}

// MARK: - Markdown Import / Export

public enum MarkdownCodec {
    public static func export(title: String, blocks: [TypedBlock]) -> String {
        var lines: [String] = ["# \(title)", ""]
        for block in blocks {
            switch block.kind {
            case .heading1: lines.append("# \(block.text)")
            case .heading2: lines.append("## \(block.text)")
            case .heading3: lines.append("### \(block.text)")
            case .paragraph: lines.append(block.text)
            case .callout:
                lines.append("> **\(block.calloutTitle):** \(block.text)")
            case .bulletList: lines.append("- \(block.text)")
            case .numberedList: lines.append("1. \(block.text)")
            case .checklist: lines.append("- [\(block.isChecked ? "x" : " ")] \(block.text)")
            case .code:
                lines.append("```\(block.language)\n\(block.text)\n```")
            case .latexMath:
                lines.append("$$\n\(block.text)\n$$")
            case .unitCalc:
                let res = block.calcResultText.map { " = \($0)" } ?? ""
                lines.append("`\(block.text)\(res)`")
            case .inlineSketch:
                lines.append("![Inline Sketch](sketch://\(block.id.uuidString))")
            case .divider:
                lines.append("---")
            case .table:
                if let header = block.tableRows.first {
                    lines.append("| " + header.joined(separator: " | ") + " |")
                    lines.append("| " + header.map { _ in "---" }.joined(separator: " | ") + " |")
                    for row in block.tableRows.dropFirst() {
                        lines.append("| " + row.joined(separator: " | ") + " |")
                    }
                }
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    public static func importMarkdown(_ markdown: String) -> [TypedBlock] {
        var blocks: [TypedBlock] = []
        let lines = markdown.components(separatedBy: .newlines)
        var i = 0
        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            if line.isEmpty { i += 1; continue }
            if line.hasPrefix("### ") {
                blocks.append(TypedBlock(kind: .heading3, text: String(line.dropFirst(4))))
            } else if line.hasPrefix("## ") {
                blocks.append(TypedBlock(kind: .heading2, text: String(line.dropFirst(3))))
            } else if line.hasPrefix("# ") {
                blocks.append(TypedBlock(kind: .heading1, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                blocks.append(TypedBlock(kind: .checklist, text: String(line.dropFirst(6)), isChecked: true))
            } else if line.hasPrefix("- [ ] ") {
                blocks.append(TypedBlock(kind: .checklist, text: String(line.dropFirst(6)), isChecked: false))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(TypedBlock(kind: .bulletList, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("> ") {
                blocks.append(TypedBlock(kind: .callout, text: String(line.dropFirst(2))))
            } else if line == "$$" {
                var eq: [String] = []
                i += 1
                while i < lines.count && lines[i].trimmingCharacters(in: .whitespaces) != "$$" {
                    eq.append(lines[i]); i += 1
                }
                blocks.append(TypedBlock(kind: .latexMath, text: eq.joined(separator: "\n")))
            } else if line == "---" {
                blocks.append(TypedBlock(kind: .divider))
            } else {
                blocks.append(TypedBlock(kind: .paragraph, text: line))
            }
            i += 1
        }
        return blocks
    }
}

// MARK: - Script Direction & Bangla Shaping Utilities

public enum ScriptDirectionHelper {
    public static func containsRTL(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            // Hebrew (0590-05FF), Arabic (0600-06FF, 0750-077F, 08A0-08FF, FB50-FDFF, FE70-FEFF)
            if (0x0590...0x05FF).contains(v) || (0x0600...0x06FF).contains(v) ||
               (0x0750...0x077F).contains(v) || (0xFB50...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v) {
                return true
            }
        }
        return false
    }

    public static func containsBangla(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0980...0x09FF).contains($0.value) }
    }

    /// Ensures Bangla conjuncts (juktakkhor) & vowel signs stay grapheme-safe while keeping equations LTR.
    public static func recommendedFontName(for text: String) -> String {
        if containsBangla(text) { return "Kohinoor Bangla" }
        return "System"
    }
}
