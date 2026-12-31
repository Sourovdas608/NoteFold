import NotefoldCore
import SwiftUI

// MARK: - v3.0 Semantic Design Tokens (Loaded from Assets.xcassets — Zero Hardcoded Hexes in Views)

public enum NFColorToken {
    public static let brandIndigo = Color("brandIndigo")
    public static let brandRoyalAzure = Color("brandRoyalAzure")
    public static let brandRoyalAzureFill = Color("brandRoyalAzureFill")
    public static let accentCyanText = Color("accentCyanText")
    public static let accentCyanDecorative = Color("accentCyanDecorative")
    public static let accentVioletText = Color("accentVioletText")
    public static let accentVioletDecorative = Color("accentVioletDecorative")
    public static let surfaceCanvas = Color("surfaceCanvas")
    public static let surfaceElevated = Color("surfaceElevated")
    public static let calloutSurface = Color("calloutSurface")
    public static let paperDefault = Color("paperDefault")
    public static let textPrimary = Color("textPrimary")
    public static let textSecondary = Color("textSecondary")
    public static let borderSubtle = Color("borderSubtle")
    public static let borderInteractive = Color("borderInteractive")
    public static let statusSuccess = Color("statusSuccess")
    public static let statusWarning = Color("statusWarning")
    public static let statusDanger = Color("statusDanger")
    public static let statusDangerOnCallout = Color("statusDangerOnCallout")
    public static let inkOnLightPastel = Color("inkOnLightPastel")
    public static let inkInvertedBlue = Color("inkInvertedBlue")
    public static let stickyYellow = Color("stickyYellow")
    public static let stickyRose = Color("stickyRose")
    public static let nodeBlue = Color("nodeBlue")
    public static let nodeTeal = Color("nodeTeal")
    public static let amberAccent = Color("amberAccent")
    public static let paperGuideLight = Color(nfHex: "#64748B", alpha: 0.28)
    public static let paperGuideDark = Color(nfHex: "#94A3B8", alpha: 0.18)

    /// Centralized quick-pen ink swatch definitions (hexes live solely in DesignSystem).
    public static let quickInkSwatches: [String] = [
        "#0F172A", "#1D1B4B", "#2563EB", "#0E7490", "#6D28D9", "#DC2626"
    ]

    public enum SemanticHex {
        public static let calloutLight = "#EEF2FF"
        public static let stickyYellow = "#FEF08A"
        public static let stickyRose = "#FCE7F3"
        public static let nodeBlue = "#DBEAFE"
        public static let nodeTeal = "#CCFBF1"
        public static let highlightYellow = "#FDE047"
        public static let successLight = "#1E6B47"
    }

    public static func folderFill(_ hue: FolderHue) -> Color {
        switch hue {
        case .indigo: return Color("folderIndigoFill")
        case .teal: return Color("folderTealFill")
        case .amber: return Color("folderAmberFill")
        case .coral: return Color("folderCoralFill")
        case .violet: return Color("folderVioletFill")
        case .slate: return Color("folderSlateFill")
        }
    }

    public static func folderText(_ hue: FolderHue) -> Color {
        switch hue {
        case .indigo: return Color("folderIndigoText")
        case .teal: return Color("folderTealText")
        case .amber: return Color("folderAmberText")
        case .coral: return Color("folderCoralText")
        case .violet: return Color("folderVioletText")
        case .slate: return Color("folderSlateText")
        }
    }
}

public extension Color {
    init(nfHex hex: String, alpha: Double = 1.0) {
        let c = NFColor(hex: hex, alpha: alpha)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
    }
}

public enum NFSpacing {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let cardPad: CGFloat = 12
    public static let gutter: CGFloat = 16
    public static let section: CGFloat = 24
}

public enum NFRadius {
    public static let chip: CGFloat = 8
    public static let thumb: CGFloat = 12
    public static let card: CGFloat = 16
    public static let toolbar: CGFloat = 20
    public static let modal: CGFloat = 24
}

// MARK: - Glassmorphism Modifiers (§3.4)

public struct NFGlassChromeModifier: ViewModifier {
    let cornerRadius: CGFloat
    let material: Material
    let borderInteractive: Bool

    public func body(content: Content) -> some View {
        content
            .background(material, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        borderInteractive ? NFColorToken.borderInteractive.opacity(0.6) : NFColorToken.borderSubtle.opacity(0.65),
                        lineWidth: borderInteractive ? 1.0 : 0.5
                    )
            )
            .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 4)
    }
}

public extension View {
    func nfGlassToolbar(cornerRadius: CGFloat = NFRadius.toolbar) -> some View {
        modifier(NFGlassChromeModifier(cornerRadius: cornerRadius, material: .ultraThinMaterial, borderInteractive: false))
    }

    func nfGlassPanel(cornerRadius: CGFloat = NFRadius.card, interactiveBorder: Bool = false) -> some View {
        modifier(NFGlassChromeModifier(cornerRadius: cornerRadius, material: .regularMaterial, borderInteractive: interactiveBorder))
    }

    func nfInteractiveFieldBorder(cornerRadius: CGFloat = NFRadius.toolbar) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(NFColorToken.borderInteractive, lineWidth: 1.0)
        )
    }
}

// MARK: - Custom 24pt Tool Icon Badge (§3.3)

public struct NFToolIconButton: View {
    public let assetName: String?
    public let systemName: String
    public let label: String
    public let isActive: Bool
    public let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    public init(
        assetName: String? = nil,
        systemName: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) {
        self.assetName = assetName
        self.systemName = systemName
        self.label = label
        self.isActive = isActive
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                if isActive {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(NFColorToken.brandRoyalAzure.opacity(colorScheme == .dark ? 0.25 : 0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(NFColorToken.brandRoyalAzure, lineWidth: 1.5)
                        )
                }
                Group {
                    if let asset = assetName {
                        Image(asset)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: systemName)
                            .font(.system(size: 17, weight: .medium))
                    }
                }
                .foregroundStyle(isActive ? NFColorToken.brandRoyalAzure : NFColorToken.textPrimary)
            }
            .frame(width: 44, height: 44) // Mandatory >= 44x44pt touch target
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help(label)
    }
}

// MARK: - Paper Template Renderer (Supports Smart Paper Inversion, §2.1 & §3.5)

public struct PaperTemplateCanvas: View {
    public let template: PaperTemplate
    public let isDarkInverted: Bool
    public let showLabels: Bool

    public init(template: PaperTemplate, isDarkInverted: Bool, showLabels: Bool = true) {
        self.template = template
        self.isDarkInverted = isDarkInverted
        self.showLabels = showLabels
    }

    public var body: some View {
        let baseColor = isDarkInverted ? Color(nfHex: "#181C24") : Color(nfHex: "#FAF7F0")
        let guideColor = isDarkInverted ? Color(nfHex: "#94A3B8", alpha: 0.14) : Color(nfHex: "#64748B", alpha: 0.22)
        let accentLine = isDarkInverted ? Color(nfHex: "#F87171", alpha: 0.28) : Color(nfHex: "#DC2626", alpha: 0.25)

        ZStack {
            baseColor
            Canvas { ctx, size in
                switch template {
                case .blank:
                    break
                case .dotted:
                    let step: CGFloat = 24
                    var y: CGFloat = step
                    while y < size.height {
                        var x: CGFloat = step
                        while x < size.width {
                            ctx.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)), with: .color(guideColor))
                            x += step
                        }
                        y += step
                    }
                case .ruled, .narrowRuled:
                    let step: CGFloat = template == .narrowRuled ? 22 : 30
                    var y: CGFloat = 56
                    while y < size.height {
                        var p = Path()
                        p.move(to: CGPoint(x: 24, y: y))
                        p.addLine(to: CGPoint(x: size.width - 24, y: y))
                        ctx.stroke(p, with: .color(guideColor), lineWidth: 0.8)
                        y += step
                    }
                    var margin = Path()
                    margin.move(to: CGPoint(x: 68, y: 0))
                    margin.addLine(to: CGPoint(x: 68, y: size.height))
                    ctx.stroke(margin, with: .color(accentLine), lineWidth: 1.0)
                case .grid, .engineeringGraph, .coordinateGrid:
                    let step: CGFloat = template == .engineeringGraph ? 16 : 24
                    var x: CGFloat = 0
                    var i = 0
                    while x <= size.width {
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                        let major = (template == .engineeringGraph && i % 5 == 0)
                        ctx.stroke(p, with: .color(guideColor.opacity(major ? 1.0 : 0.65)), lineWidth: major ? 1.2 : 0.6)
                        x += step; i += 1
                    }
                    var y: CGFloat = 0; i = 0
                    while y <= size.height {
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                        let major = (template == .engineeringGraph && i % 5 == 0)
                        ctx.stroke(p, with: .color(guideColor.opacity(major ? 1.0 : 0.65)), lineWidth: major ? 1.2 : 0.6)
                        y += step; i += 1
                    }
                    if template == .coordinateGrid {
                        var ax = Path()
                        ax.move(to: CGPoint(x: size.width / 2, y: 0)); ax.addLine(to: CGPoint(x: size.width / 2, y: size.height))
                        ax.move(to: CGPoint(x: 0, y: size.height / 2)); ax.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                        ctx.stroke(ax, with: .color(isDarkInverted ? Color(nfHex: "#93C5FD", alpha: 0.45) : Color(nfHex: "#2563EB", alpha: 0.4)), lineWidth: 1.4)
                    }
                case .cornell:
                    var cue = Path()
                    cue.move(to: CGPoint(x: size.width * 0.28, y: 72))
                    cue.addLine(to: CGPoint(x: size.width * 0.28, y: size.height - 110))
                    cue.move(to: CGPoint(x: 24, y: 72)); cue.addLine(to: CGPoint(x: size.width - 24, y: 72))
                    cue.move(to: CGPoint(x: 24, y: size.height - 110)); cue.addLine(to: CGPoint(x: size.width - 24, y: size.height - 110))
                    ctx.stroke(cue, with: .color(accentLine), lineWidth: 1.1)
                    var y: CGFloat = 104
                    while y < size.height - 116 {
                        var r = Path()
                        r.move(to: CGPoint(x: 24, y: y)); r.addLine(to: CGPoint(x: size.width - 24, y: y))
                        ctx.stroke(r, with: .color(guideColor), lineWidth: 0.7)
                        y += 28
                    }
                case .isometricGrid:
                    let step: CGFloat = 32
                    var x: CGFloat = -size.height
                    while x < size.width + size.height {
                        var p1 = Path()
                        p1.move(to: CGPoint(x: x, y: 0)); p1.addLine(to: CGPoint(x: x + size.height * 0.577, y: size.height))
                        ctx.stroke(p1, with: .color(guideColor), lineWidth: 0.7)
                        var p2 = Path()
                        p2.move(to: CGPoint(x: x, y: 0)); p2.addLine(to: CGPoint(x: x - size.height * 0.577, y: size.height))
                        ctx.stroke(p2, with: .color(guideColor), lineWidth: 0.7)
                        x += step
                    }
                case .musicStaff:
                    var groupY: CGFloat = 64
                    while groupY < size.height - 60 {
                        for line in 0..<5 {
                            let y = groupY + CGFloat(line) * 9
                            var p = Path()
                            p.move(to: CGPoint(x: 36, y: y)); p.addLine(to: CGPoint(x: size.width - 36, y: y))
                            ctx.stroke(p, with: .color(guideColor), lineWidth: 0.8)
                        }
                        groupY += 82
                    }
                case .planner:
                    let cols = 2
                    let margin: CGFloat = 28
                    let colW = (size.width - margin * 3) / CGFloat(cols)
                    for row in 0..<3 {
                        for col in 0..<cols {
                            let r = CGRect(x: margin + CGFloat(col) * (colW + margin), y: 76 + CGFloat(row) * 190, width: colW, height: 170)
                            ctx.stroke(Path(roundedRect: r, cornerRadius: 10), with: .color(guideColor), lineWidth: 1.0)
                        }
                    }
                case .labNote:
                    let sections = ["OBJECTIVE", "APPARATUS & MATERIALS", "METHOD", "OBSERVATION & DATA", "CALCULATION & UNCERTAINTY", "CONCLUSION"]
                    var y: CGFloat = 34
                    let step = (size.height - 56) / CGFloat(sections.count)
                    for _ in sections {
                        let r = CGRect(x: 28, y: y, width: size.width - 56, height: step - 12)
                        ctx.stroke(Path(roundedRect: r, cornerRadius: 8), with: .color(guideColor), lineWidth: 1.0)
                        y += step
                    }
                }
            }
            .allowsHitTesting(false)
            if template == .labNote && showLabels {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(["OBJECTIVE", "APPARATUS & MATERIALS", "METHOD", "OBSERVATION & DATA", "CALCULATION & UNCERTAINTY", "CONCLUSION"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isDarkInverted ? Color(nfHex: "#94A3B8") : NFColorToken.textSecondary)
                            .padding(.top, 8)
                            .padding(.leading, 38)
                        Spacer()
                    }
                }
                .padding(.vertical, 34)
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Diagonal-Striped Washi Tape Strip (Active Recall, High-Contrast Dark Label)

public struct WashiTapeStripView: View {
    public let item: TapeStripItem
    public let onToggleReveal: () -> Void

    public init(item: TapeStripItem, onToggleReveal: @escaping () -> Void) {
        self.item = item
        self.onToggleReveal = onToggleReveal
    }

    public var body: some View {
        Button(action: onToggleReveal) {
            ZStack {
                if item.isRevealed {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(nfHex: item.patternHex), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .background(Color(nfHex: item.patternHex, alpha: 0.12), in: RoundedRectangle(cornerRadius: 6))
                    HStack(spacing: 6) {
                        Image(systemName: "eye")
                        Text("Tap to re-hide")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NFColorToken.textPrimary)
                } else {
                    ZStack {
                        Color(nfHex: item.patternHex, alpha: 0.94)
                        Canvas { ctx, size in
                            var x: CGFloat = -size.height
                            while x < size.width + size.height {
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: size.height))
                                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                                ctx.stroke(p, with: .color(.white.opacity(0.32)), lineWidth: 8)
                                x += 18
                            }
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash.fill")
                            Text(item.label)
                        }
                        .font(.system(size: 11, weight: .bold))
                        // Always dark ink #1C1917 for guaranteed WCAG AA on colorful pastel washi tape!
                        .foregroundStyle(NFColorToken.inkOnLightPastel)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.65), in: Capsule())
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 4, x: 0, y: 2)
                }
            }
            .frame(width: item.frame.width, height: item.frame.height)
            .rotationEffect(.degrees(item.angleDegrees))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.isRevealed ? "Tape revealed. Tap to hide answer." : "\(item.label). Double tap to reveal.")
    }
}

// MARK: - Citation Pill & Status Badges

public struct CitationChipView: View {
    public let citation: CitationRef
    public let action: () -> Void

    public init(citation: CitationRef, action: @escaping () -> Void) {
        self.citation = citation
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: citation.isLowConfidence ? "exclamationmark.triangle.fill" : "doc.text.magnifyingglass")
                    .font(.system(size: 10, weight: .semibold))
                Text("p. \(citation.pageNumber) • \(citation.documentTitle)")
                    .lineLimit(1)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(citation.isLowConfidence ? NFColorToken.statusWarning : NFColorToken.brandRoyalAzure)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                (citation.isLowConfidence ? NFColorToken.statusWarning : NFColorToken.brandRoyalAzure).opacity(0.12),
                in: Capsule()
            )
            .overlay(
                Capsule().strokeBorder((citation.isLowConfidence ? NFColorToken.statusWarning : NFColorToken.brandRoyalAzure).opacity(0.45), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .frame(minHeight: 32)
        .accessibilityLabel("Citation page \(citation.pageNumber) in \(citation.documentTitle)")
    }
}

public struct NFEmptyStateView: View {
    public let systemImage: String
    public let title: String
    public let subtitle: String
    public var actionTitle: String? = nil
    public var action: (() -> Void)? = nil

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(NFColorToken.textSecondary)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(NFColorToken.textPrimary)
            Text(subtitle)
                .font(.system(size: 14))
                .foregroundStyle(NFColorToken.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                    .padding(.top, 4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
