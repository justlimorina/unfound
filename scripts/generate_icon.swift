#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(pixels: Int) -> Data {
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    cg.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // macOS squircle background inset
    let inset = size * 0.08
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Deep slate-obsidian dark gradient
    cg.saveGState()
    cg.addPath(squircle)
    cg.clip()

    let colors = [
        NSColor(calibratedRed: 0.14, green: 0.17, blue: 0.24, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.13, alpha: 1.0).cgColor
    ] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(
        grad,
        start: CGPoint(x: size * 0.5, y: rect.maxY),
        end: CGPoint(x: size * 0.5, y: rect.minY),
        options: []
    )

    // Subtle top highlight glow
    let glowColors = [
        NSColor(calibratedRed: 0.26, green: 0.62, blue: 1.0, alpha: 0.24).cgColor,
        NSColor(calibratedRed: 0.26, green: 0.62, blue: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0.0, 1.0])!
    cg.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: size * 0.5, y: size * 0.78),
        startRadius: 0,
        endCenter: CGPoint(x: size * 0.5, y: size * 0.78),
        endRadius: size * 0.52,
        options: []
    )
    cg.restoreGState()

    // Crisp rim border
    cg.saveGState()
    cg.addPath(squircle)
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    cg.setLineWidth(max(1.0, size * 0.014))
    cg.strokePath()
    cg.restoreGState()

    // Stylized folder body (vibrant electric cyan-blue)
    let fw = rect.width * 0.64
    let fh = rect.height * 0.48
    let fx = rect.midX - fw * 0.5
    let fy = rect.midY - fh * 0.52

    // Back tab
    let tabPath = CGMutablePath()
    let tabR = fw * 0.08
    let tabRect = CGRect(x: fx, y: fy + fh * 0.62, width: fw * 0.42, height: fh * 0.44)
    tabPath.addRoundedRect(in: tabRect, cornerWidth: tabR, cornerHeight: tabR)
    cg.setFillColor(NSColor(calibratedRed: 0.16, green: 0.45, blue: 0.85, alpha: 1.0).cgColor)
    cg.addPath(tabPath)
    cg.fillPath()

    // Front folder plate with gradient
    let frontRect = CGRect(x: fx, y: fy, width: fw, height: fh * 0.82)
    let frontPath = CGPath(roundedRect: frontRect, cornerWidth: fw * 0.11, cornerHeight: fw * 0.11, transform: nil)
    cg.saveGState()
    cg.addPath(frontPath)
    cg.clip()
    let folderColors = [
        NSColor(calibratedRed: 0.28, green: 0.70, blue: 1.0, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.14, green: 0.44, blue: 0.92, alpha: 1.0).cgColor
    ] as CFArray
    let folderGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: folderColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(
        folderGrad,
        start: CGPoint(x: frontRect.midX, y: frontRect.maxY),
        end: CGPoint(x: frontRect.midX, y: frontRect.minY),
        options: []
    )
    cg.restoreGState()

    // Signature "/_" editable-path prompt glyph etched on the folder
    let strokeW = max(1.5, size * 0.042)
    cg.setStrokeColor(NSColor(calibratedRed: 0.06, green: 0.10, blue: 0.18, alpha: 0.92).cgColor)
    cg.setLineWidth(strokeW)
    cg.setLineCap(.round)

    // Forward slash `/`
    cg.move(to: CGPoint(x: frontRect.midX - fw * 0.13, y: frontRect.midY - fh * 0.17))
    cg.addLine(to: CGPoint(x: frontRect.midX - fw * 0.01, y: frontRect.midY + fh * 0.17))
    cg.strokePath()

    // Prompt cursor bar `_`
    cg.move(to: CGPoint(x: frontRect.midX + fw * 0.05, y: frontRect.midY - fh * 0.15))
    cg.addLine(to: CGPoint(x: frontRect.midX + fw * 0.21, y: frontRect.midY - fh * 0.15))
    cg.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let specs: [(String, Int)] = [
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

for (name, px) in specs {
    let data = renderIcon(pixels: px)
    try data.write(to: iconsetURL.appendingPathComponent(name))
}
print("Generated iconset at \(iconsetURL.path)")
