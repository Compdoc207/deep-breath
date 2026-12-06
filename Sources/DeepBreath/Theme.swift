import SwiftUI
import AppKit
import CoreText

// MARK: - Colour (Tactile Scandinavian Paper)

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

enum Paper {
    static let bg = Color(hex: 0xF7F5F0)          // warm archival paper
    static let linen = Color(hex: 0xFCFBF8)       // cards and panels
    static let line = Color(hex: 0xE5E1D8)        // sand hairlines
    static let lineStrong = Color(hex: 0xD3CEC2)  // hovered border
    static let ink = Color(hex: 0x1F1E1B)         // charcoal ink
    static let stone = Color(hex: 0x6B675E)       // labels
    static let moss = Color(hex: 0x2F4F3E)        // primary buttons, focus
    static let mossDark = Color(hex: 0x26412F)
    static let terra = Color(hex: 0xB85D3B)       // things that need Kev
    static let hover = Color(hex: 0xEFECE4)
    static let tick = Color(hex: 0xCFC9BC)

    // Clean tree colours
    static let brick = Color(hex: 0xB5432F)
    static let ochre = Color(hex: 0xB8893B)
    static let green = Color(hex: 0x71A010)
}

/// The clean-score colour: brick red when low, ochre midway, brand green when the Mac is in good shape.
enum TreeColour {
    private static let stops: [(Double, (Double, Double, Double))] = [
        (0, (181, 67, 47)), (20, (181, 67, 47)), (55, (184, 137, 59)), (100, (113, 160, 16))
    ]

    static func rgb(_ score: Double) -> (Double, Double, Double) {
        let v = min(100, max(0, score))
        for i in 1..<stops.count {
            let (a, ca) = stops[i - 1], (b, cb) = stops[i]
            if v <= b {
                let t = b == a ? 0 : (v - a) / (b - a)
                return (ca.0 + (cb.0 - ca.0) * t, ca.1 + (cb.1 - ca.1) * t, ca.2 + (cb.2 - ca.2) * t)
            }
        }
        return stops.last!.1
    }

    static func color(_ score: Double) -> Color {
        let c = rgb(score)
        return Color(.sRGB, red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255, opacity: 1)
    }

    static func nsColor(_ score: Double) -> NSColor {
        let c = rgb(score)
        return NSColor(srgbRed: c.0 / 255, green: c.1 / 255, blue: c.2 / 255, alpha: 1)
    }
}

extension Pressure {
    var colour: Color {
        switch self {
        case .normal: return Paper.green
        case .elevated: return Paper.ochre
        case .critical: return Paper.brick
        }
    }
}

// MARK: - Type (Newsreader, Plus Jakarta Sans, IBM Plex Mono — bundled, open licence)

enum Typeface {
    static func registerBundledFonts() {
        guard let dir = ResourceLocator.url("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        for file in files where ["ttf", "otf"].contains(file.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }

    private static func available(_ family: String) -> Bool {
        NSFontManager.shared.availableMembers(ofFontFamily: family) != nil
    }

    static func heading(_ size: CGFloat) -> Font {
        available("Newsreader")
            ? .custom("Newsreader", size: size).weight(.medium)
            : .system(size: size, weight: .medium, design: .serif)
    }

    static func body(_ size: CGFloat = 15, weight: Font.Weight = .regular) -> Font {
        available("Plus Jakarta Sans")
            ? .custom("Plus Jakarta Sans", size: size).weight(weight)
            : .system(size: size, weight: weight)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        (available("IBM Plex Mono")
            ? Font.custom("IBM Plex Mono", size: size).weight(weight)
            : Font.system(size: size, weight: weight, design: .monospaced))
            .monospacedDigit()
    }
}

// MARK: - Controls

/// 3px corners, hairline borders, hover tints the paper. Never pills, never shadows.
struct PaperButtonStyle: ButtonStyle {
    var primary = false
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        PaperButtonBody(configuration: configuration, primary: primary, compact: compact)
    }

    private struct PaperButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let primary: Bool
        let compact: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(Typeface.body(compact ? 13 : 15, weight: .semibold))
                .foregroundStyle(primary ? Paper.linen : Paper.ink)
                .padding(.horizontal, compact ? 12 : 18)
                .frame(minHeight: compact ? 30 : 40)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(primary ? (hovering ? Paper.mossDark : Paper.moss) : (hovering ? Paper.hover : Paper.linen))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(primary ? (hovering ? Paper.mossDark : Paper.moss) : (hovering ? Paper.lineStrong : Paper.line), lineWidth: 1)
                )
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.15), value: hovering)
        }
    }
}

/// A linen panel with a sand hairline: the only "card" in the system.
struct Hairline: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Paper.linen)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Paper.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

extension View {
    func hairlinePanel() -> some View { modifier(Hairline()) }
}

// MARK: - Logo

enum Logo {
    /// The full power-tree logo (used for the app icon).
    static let image: NSImage? = load("logo.png")
    /// Just the tree, at 4x, on the same 154 x 174 canvas as the logo.
    static let tree: NSImage? = load("logo-tree.png")

    /// A copy of a template image filled with one colour.
    static func tinted(_ image: NSImage, _ colour: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            colour.set()
            rect.fill(using: .sourceIn)
            return true
        }
    }

    private static func load(_ name: String) -> NSImage? {
        guard let url = ResourceLocator.url(name) else { return nil }
        return NSImage(contentsOf: url)
    }
}

/// The logo's outer ring, measured from the 154 x 174 logo and drawn as a vector so it stays crisp.
/// It is a circle open at the top, cut by a straight-sided slot where the tree stands.
enum LogoGeometry {
    static let canvas = CGSize(width: 154, height: 174)
    static let aspect = canvas.width / canvas.height
    static let centre = CGPoint(x: 76.5, y: 97.5)
    static let outer: CGFloat = 75.5
    static let inner: CGFloat = 52.5
    static let slotHalfWidth: CGFloat = 27.6
    /// Ring ends in screen degrees (0 = right, 90 = down): from the right of the slot, clockwise round to the left.
    static let startDegrees = -64.5
    static let endDegrees = 244.5

    /// The ring from its right-hand end, clockwise, filled to `fraction` (0...1). Coordinates are y-down.
    static func ring(in rect: CGRect, fraction: Double) -> CGPath {
        let f = max(0, min(1, fraction))
        guard f > 0.001 else { return CGMutablePath() }
        let s = min(rect.width / canvas.width, rect.height / canvas.height)
        let ox = rect.midX - canvas.width * s / 2
        let oy = rect.midY - canvas.height * s / 2
        let c = CGPoint(x: ox + centre.x * s, y: oy + centre.y * s)
        // Start a little inside the slot so the slot cuts the end flat, like the logo.
        let a0 = (startDegrees - 8) * .pi / 180
        let a1 = (f >= 0.999 ? endDegrees + 8 : startDegrees + f * (endDegrees - startDegrees)) * .pi / 180
        let wedge = CGMutablePath()
        wedge.addArc(center: c, radius: outer * s, startAngle: a0, endAngle: a1, clockwise: false)
        wedge.addArc(center: c, radius: inner * s, startAngle: a1, endAngle: a0, clockwise: true)
        wedge.closeSubpath()
        let slot = CGPath(rect: CGRect(x: c.x - slotHalfWidth * s, y: oy - 1,
                                       width: slotHalfWidth * 2 * s, height: c.y - oy + 1),
                          transform: nil)
        return wedge.subtracting(slot)
    }
}

struct LogoRingShape: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }
    func path(in rect: CGRect) -> Path { Path(LogoGeometry.ring(in: rect, fraction: fraction)) }
}

/// The power tree on its own, tinted any colour.
struct TreeMark: View {
    var colour: Color
    var body: some View {
        if let img = Logo.tree {
            Image(nsImage: img)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .aspectRatio(LogoGeometry.aspect, contentMode: .fit)
                .foregroundStyle(colour)
        } else {
            Image(systemName: "tree.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(colour)
        }
    }
}

/// The whole logo, with the outer ring working as a gauge: filled to `fraction` in `ringColour`,
/// the rest of the ring in sand.
struct LogoMark: View {
    var fraction: Double = 1
    var ringColour: Color = Paper.green
    var treeColour: Color = Paper.green
    var track: Color = Paper.line

    var body: some View {
        ZStack {
            LogoRingShape(fraction: 1).fill(track)
            LogoRingShape(fraction: fraction).fill(ringColour)
            TreeMark(colour: treeColour)
        }
        .aspectRatio(LogoGeometry.aspect, contentMode: .fit)
    }
}

// MARK: - Formatting

enum Fmt {
    static let gib = 1_073_741_824.0

    static func gb(_ bytes: UInt64, digits: Int = 1) -> String {
        String(format: "%.\(digits)f", Double(bytes) / gib)
    }

    static func gbLabel(_ bytes: UInt64) -> String {
        let g = Double(bytes) / gib
        if g < 1 { return String(format: "%.0f MB", Double(bytes) / 1_048_576) }
        return String(format: "%.1f GB", g)
    }

    static func duration(since date: Date, now: Date = Date()) -> String {
        let mins = max(0, Int(now.timeIntervalSince(date) / 60))
        if mins < 1 { return "under a minute" }
        if mins < 60 { return "\(mins) min" }
        if mins >= 48 * 60 { return "\(mins / 1440) days" }
        let h = mins / 60, m = mins % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    static func idleLabel(minutes: Int) -> String {
        minutes < 60 ? "\(minutes) minutes" : (minutes % 60 == 0 ? "\(minutes / 60) hour\(minutes == 60 ? "" : "s")" : "\(minutes) minutes")
    }
}
