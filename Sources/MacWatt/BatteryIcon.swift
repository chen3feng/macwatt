import AppKit

/// Draws a menu-bar battery icon that mirrors the system style, optionally
/// with the charge percentage rendered inside the battery.
enum BatteryIconRenderer {
    static func image(
        percent: Int,
        charging: Bool,
        showPercent: Bool,
        tint: NSColor = .labelColor
    ) -> NSImage {
        let clamped = max(0, min(100, percent))
        let size = NSSize(width: 27, height: 14)

        return NSImage(size: size, flipped: false) { _ in
            let body = NSRect(x: 0.6, y: 1.6, width: 22.8, height: 10.4)
            let cap = NSRect(x: 23.4, y: 4.4, width: 2.2, height: 4.8)
            let inner = body.insetBy(dx: 2.2, dy: 2.2)

            tint.setStroke()
            let outline = NSBezierPath(roundedRect: body, xRadius: 2.8, yRadius: 2.8)
            outline.lineWidth = 1.3
            outline.stroke()

            tint.setFill()
            NSBezierPath(roundedRect: cap, xRadius: 0.8, yRadius: 0.8).fill()

            let fillWidth = inner.width * CGFloat(clamped) / 100
            let fillRect = NSRect(x: inner.minX, y: inner.minY, width: fillWidth, height: inner.height)
            if fillWidth > 0 {
                NSBezierPath(roundedRect: fillRect, xRadius: 1.2, yRadius: 1.2).fill()
            }

            if showPercent {
                let fontSize: CGFloat = clamped >= 100 ? 6.5 : 7.6
                let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: tint,
                ]
                let text = "\(clamped)" as NSString
                let textSize = text.size(withAttributes: attrs)
                let boltWidth: CGFloat = charging ? 5.0 : 0
                let gap: CGFloat = charging ? 0.9 : 0
                let textCenterX = inner.midX + (boltWidth + gap) / 2
                let textRect = NSRect(
                    x: textCenterX - textSize.width / 2,
                    y: inner.midY - textSize.height / 2,
                    width: textSize.width,
                    height: textSize.height
                )

                punchOut(text, in: textRect, attributes: attrs, clip: fillRect)
                stroke(text, in: textRect, font: font, color: tint)

                if charging {
                    let boltRect = NSRect(
                        x: inner.minX,
                        y: inner.midY - 3.0,
                        width: boltWidth,
                        height: 6.0
                    )
                    drawBolt(in: boltRect, tint: tint, fillRect: fillRect)
                }
            } else if charging {
                let boltRect = NSRect(
                    x: inner.midX - 2.5,
                    y: inner.midY - 3.0,
                    width: 5.0,
                    height: 6.0
                )
                drawBolt(in: boltRect, tint: tint, fillRect: fillRect)
            }
            return true
        }
    }

    /// Erases the glyphs from the filled part of the battery so the menu bar
    /// background shows through, matching the system icon.
    private static func punchOut(
        _ text: NSString,
        in rect: NSRect,
        attributes: [NSAttributedString.Key: Any],
        clip: NSRect
    ) {
        guard let context = NSGraphicsContext.current else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: clip).addClip()
        context.compositingOperation = .destinationOut
        text.draw(in: rect, withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Outlines the glyphs in the icon color so they stay legible when they
    /// extend past the filled part of the battery.
    private static func stroke(_ text: NSString, in rect: NSRect, font: NSFont, color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .strokeWidth: 3.0,
        ]
        text.draw(in: rect, withAttributes: attributes)
    }

    private static func drawBolt(in rect: NSRect, tint: NSColor, fillRect: NSRect) {
        let bolt = boltPath(in: rect)
        if let context = NSGraphicsContext.current {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: fillRect).addClip()
            context.compositingOperation = .destinationOut
            bolt.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        tint.setStroke()
        bolt.lineWidth = 0.5
        bolt.stroke()
    }

    private static func boltPath(in rect: NSRect) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + rect.width * 0.55, y: rect.minY))
        path.line(to: NSPoint(x: rect.minX + rect.width * 0.15, y: rect.minY + rect.height * 0.55))
        path.line(to: NSPoint(x: rect.minX + rect.width * 0.45, y: rect.minY + rect.height * 0.55))
        path.line(to: NSPoint(x: rect.minX + rect.width * 0.35, y: rect.maxY))
        path.line(to: NSPoint(x: rect.minX + rect.width * 0.85, y: rect.minY + rect.height * 0.4))
        path.line(to: NSPoint(x: rect.minX + rect.width * 0.55, y: rect.minY + rect.height * 0.4))
        path.close()
        return path
    }
}
