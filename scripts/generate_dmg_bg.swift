#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_dmg_bg.swift <output_png_path> [version]\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let version = CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : "0.1.0"

// 660x400 points rendered at 2x (1320x800 pixels) for crisp Retina DMG background
let widthPt: CGFloat = 660
let heightPt: CGFloat = 400
let scale: Int = 2
let pxW = Int(widthPt) * scale
let pxH = Int(heightPt) * scale

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pxW,
    pixelsHigh: pxH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
rep.size = NSSize(width: widthPt, height: heightPt)

let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// Deep dark gradient canvas
let bgColors = [
    NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.18, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 1.0).cgColor
] as CFArray
let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0.0, 1.0])!
cg.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: widthPt * 0.5, y: heightPt),
    end: CGPoint(x: widthPt * 0.5, y: 0),
    options: []
)

// Subtle cyan-blue ambient radial glow behind center
let glowColors = [
    NSColor(calibratedRed: 0.20, green: 0.56, blue: 1.0, alpha: 0.18).cgColor,
    NSColor(calibratedRed: 0.20, green: 0.56, blue: 1.0, alpha: 0.0).cgColor
] as CFArray
let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0.0, 1.0])!
cg.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: widthPt * 0.5, y: heightPt * 0.56),
    startRadius: 0,
    endCenter: CGPoint(x: widthPt * 0.5, y: heightPt * 0.56),
    endRadius: 270,
    options: []
)

// Subtle drop-zone dashed rounded box around Applications icon slot (right side: x=480, y=200 in top-down -> y=200 in bottom-up)
let slotRect = CGRect(x: 412, y: 126, width: 136, height: 148)
let slotPath = CGPath(roundedRect: slotRect, cornerWidth: 18, cornerHeight: 18, transform: nil)
cg.saveGState()
cg.addPath(slotPath)
cg.setFillColor(NSColor.white.withAlphaComponent(0.03).cgColor)
cg.fillPath()
cg.addPath(slotPath)
cg.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
cg.setLineWidth(1.5)
cg.setLineDash(phase: 0, lengths: [6, 5])
cg.strokePath()
cg.restoreGState()

// Sleek center arrow pointing from Unfound.app (left) to Applications (right)
cg.saveGState()
let arrowColor = NSColor(calibratedRed: 0.40, green: 0.75, blue: 1.0, alpha: 0.85).cgColor
cg.setStrokeColor(arrowColor)
cg.setLineWidth(3.0)
cg.setLineCap(.round)
cg.setLineJoin(.round)

// Arrow shaft
let arrowY: CGFloat = 200
cg.move(to: CGPoint(x: 282, y: arrowY))
cg.addLine(to: CGPoint(x: 374, y: arrowY))
cg.strokePath()

// Arrow head
cg.move(to: CGPoint(x: 358, y: arrowY + 13))
cg.addLine(to: CGPoint(x: 376, y: arrowY))
cg.addLine(to: CGPoint(x: 358, y: arrowY - 13))
cg.strokePath()
cg.restoreGState()

// Header title: "Unfound"
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 22, weight: .bold),
    .foregroundColor: NSColor.white.withAlphaComponent(0.94)
]
let title = NSAttributedString(string: "Unfound", attributes: titleAttrs)
let titleSize = title.size()
title.draw(at: NSPoint(x: (widthPt - titleSize.width) / 2, y: heightPt - 54))

// Subtitle version pill text
let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium),
    .foregroundColor: NSColor(calibratedRed: 0.52, green: 0.78, blue: 1.0, alpha: 0.85)
]
let sub = NSAttributedString(string: "v\(version) • Native macOS File Manager", attributes: subAttrs)
let subSize = sub.size()
sub.draw(at: NSPoint(x: (widthPt - subSize.width) / 2, y: heightPt - 76))

// Bottom instruction text
let footAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
    .foregroundColor: NSColor.white.withAlphaComponent(0.58)
]
let foot = NSAttributedString(string: "Drag Unfound into Applications to install", attributes: footAttrs)
let footSize = foot.size()
foot.draw(at: NSPoint(x: (widthPt - footSize.width) / 2, y: 28))

NSGraphicsContext.restoreGraphicsState()

let pngData = rep.representation(using: .png, properties: [:])!
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outputURL)
print("Generated Retina DMG background at \(outputURL.path)")
