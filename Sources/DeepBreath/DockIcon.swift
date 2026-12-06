import AppKit

/// The live Dock icon: the power-tree tile whose ring shows the clean score, red to green.
final class DockIconController {
    private var enabled = true
    private var lastDrawn: Int?

    func setEnabled(_ on: Bool) {
        enabled = on
        lastDrawn = nil
        if !on { NSApplication.shared.applicationIconImage = nil }
    }

    func update(score: Double) {
        guard enabled else { return }
        let rounded = Int(score.rounded())
        guard rounded != lastDrawn else { return }
        lastDrawn = rounded
        NSApplication.shared.applicationIconImage = Self.image(score: score)
    }

    static func image(score: Double) -> NSImage {
        let size = NSSize(width: 512, height: 512)
        let colour = TreeColour.nsColor(score)
        let tree = Logo.tree.map { Logo.tinted($0, colour) }
        return NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // Apple's macOS tile: 412 of 512, rounded.
            let tile = rect.insetBy(dx: 50, dy: 50)
            ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 92, cornerHeight: 92, transform: nil))
            ctx.setFillColor(NSColor(srgbRed: 229 / 255, green: 225 / 255, blue: 216 / 255, alpha: 1).cgColor)
            ctx.fillPath()
            let paper = tile.insetBy(dx: 1.5, dy: 1.5)
            ctx.addPath(CGPath(roundedRect: paper, cornerWidth: 90.5, cornerHeight: 90.5, transform: nil))
            ctx.setFillColor(NSColor(srgbRed: 247 / 255, green: 245 / 255, blue: 240 / 255, alpha: 1).cgColor)
            ctx.fillPath()

            let h: CGFloat = 300
            let w = h * LogoGeometry.aspect
            let logo = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
            ctx.addPath(LogoGeometry.ring(in: logo, fraction: 1))
            ctx.setFillColor(NSColor(srgbRed: 229 / 255, green: 225 / 255, blue: 216 / 255, alpha: 1).cgColor)
            ctx.fillPath()
            ctx.addPath(LogoGeometry.ring(in: logo, fraction: score / 100))
            ctx.setFillColor(colour.cgColor)
            ctx.fillPath()
            tree?.draw(in: logo, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
    }
}
