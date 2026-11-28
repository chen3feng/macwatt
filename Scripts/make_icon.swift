#!/usr/bin/env swift
// Generates Resources/AppIcon.icns from a simple drawn icon.
// Usage: swift Scripts/make_icon.swift

import AppKit
import Foundation
import Darwin

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func draw(size: CGFloat, in rect: NSRect) {
    let inset = size * 0.06
    let body = rect.insetBy(dx: inset, dy: inset)
    let radius = size * 0.235

    let background = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.19, alpha: 1.0),
        NSColor(calibratedRed: 0.26, green: 0.20, blue: 0.55, alpha: 1.0)
    ])!
    gradient.draw(in: background, angle: -60)

    // Subtle inner highlight
    NSColor.white.withAlphaComponent(0.08).setStroke()
    background.lineWidth = max(1, size * 0.008)
    background.stroke()

    // Lightning bolt
    let points: [(CGFloat, CGFloat)] = [
        (0.565, 0.135),
        (0.295, 0.555),
        (0.475, 0.555),
        (0.405, 0.870),
        (0.705, 0.435),
        (0.525, 0.435)
    ]
    let bolt = NSBezierPath()
    for (index, point) in points.enumerated() {
        let p = NSPoint(x: rect.minX + point.0 * size, y: rect.minY + point.1 * size)
        if index == 0 { bolt.move(to: p) } else { bolt.line(to: p) }
    }
    bolt.close()

    NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.28, alpha: 1.0).setFill()
    bolt.fill()

    // Soft glow around the bolt
    let glow = bolt.copy() as! NSBezierPath
    NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.20, alpha: 0.35).setStroke()
    glow.lineWidth = size * 0.02
    glow.stroke()
}

func makePNG(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    draw(size: CGFloat(size), in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])
}

let variants: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for variant in variants {
    guard let data = makePNG(size: variant.pixels) else {
        FileHandle.standardError.write("Failed to render \(variant.name)\n".data(using: .utf8)!)
        exit(1)
    }
    try! data.write(to: iconset.appendingPathComponent(variant.name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try! process.run()
process.waitUntilExit()

if process.terminationStatus == 0 {
    print("✓ Wrote Resources/AppIcon.icns")
} else {
    FileHandle.standardError.write("iconutil failed\n".data(using: .utf8)!)
    exit(1)
}
