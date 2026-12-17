#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp 1024x1024 macOS app icon PNG + full `.icns` iconset for BezelLine.
let fileManager = FileManager.default
let rootDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : fileManager.currentDirectoryPath)
let resourcesDir = rootDir.appendingPathComponent("Resources")
let docsDir = rootDir.appendingPathComponent("docs")
let iconsetDir = fileManager.temporaryDirectory.appendingPathComponent("BezelLine-\(UUID().uuidString).iconset")

try fileManager.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
try fileManager.createDirectory(at: docsDir, withIntermediateDirectories: true)
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS standard icon margin (~9.7% inset on each side)
    let inset = s * 0.097
    let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = tileRect.width * 0.225

    // Subtle drop shadow behind tile
    ctx.saveGState()
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.036, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    ctx.setFillColor(CGColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 1))
    ctx.addPath(tilePath)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle tile
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Deep obsidian-navy vertical gradient background
    let bgColors = [
        CGColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 1.0),
        CGColor(red: 0.07, green: 0.11, blue: 0.18, alpha: 1.0),
        CGColor(red: 0.10, green: 0.15, blue: 0.24, alpha: 1.0)
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: tileRect.midX, y: tileRect.minY),
        end: CGPoint(x: tileRect.midX, y: tileRect.maxY),
        options: []
    )

    // Subtle ambient cyan radial glow behind the bezel seam
    let glowCenter = CGPoint(x: tileRect.minX + tileRect.width * 0.415, y: tileRect.midY)
    let radialColors = [
        CGColor(red: 0.16, green: 0.86, blue: 1.0, alpha: 0.24),
        CGColor(red: 0.16, green: 0.86, blue: 1.0, alpha: 0.0)
    ] as CFArray
    let radGrad = CGGradient(colorsSpace: colorSpace, colors: radialColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        radGrad,
        startCenter: glowCenter,
        startRadius: 0,
        endCenter: glowCenter,
        endRadius: tileRect.width * 0.48,
        options: []
    )

    // Left Portrait Display + Right Landscape Display separated by a clean physical bezel gap
    let gap = tileRect.width * 0.044
    let seamX = tileRect.minX + tileRect.width * 0.415
    let leftW = tileRect.width * 0.255
    let leftH = tileRect.height * 0.58
    let rightW = tileRect.width * 0.425
    let rightH = tileRect.height * 0.37

    let leftRect = CGRect(
        x: seamX - gap * 0.5 - leftW,
        y: tileRect.midY - leftH * 0.5,
        width: leftW,
        height: leftH
    )
    let rightRect = CGRect(
        x: seamX + gap * 0.5,
        y: tileRect.midY - rightH * 0.5,
        width: rightW,
        height: rightH
    )

    func drawDisplayPanel(_ rect: CGRect, highlightRightEdge: Bool) {
        let r = tileRect.width * 0.045
        let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let panelColors = [
            CGColor(red: 0.11, green: 0.16, blue: 0.25, alpha: 0.96),
            CGColor(red: 0.17, green: 0.24, blue: 0.36, alpha: 0.96)
        ] as CFArray
        let grad = CGGradient(colorsSpace: colorSpace, colors: panelColors, locations: [0.0, 1.0])!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.maxX, y: rect.maxY),
            options: []
        )

        // Glowing cyan seam edge along the inner touching bezel
        let edgeGlowW = rect.width * 0.24
        let edgeColors = [
            CGColor(red: 0.22, green: 0.92, blue: 1.0, alpha: 0.40),
            CGColor(red: 0.22, green: 0.92, blue: 1.0, alpha: 0.0)
        ] as CFArray
        let edgeGrad = CGGradient(colorsSpace: colorSpace, colors: edgeColors, locations: [0.0, 1.0])!
        let edgeRect = highlightRightEdge
            ? CGRect(x: rect.maxX - edgeGlowW, y: rect.minY, width: edgeGlowW, height: rect.height)
            : CGRect(x: rect.minX, y: rect.minY, width: edgeGlowW, height: rect.height)
        ctx.saveGState()
        ctx.clip(to: edgeRect)
        ctx.drawLinearGradient(
            edgeGrad,
            start: CGPoint(x: highlightRightEdge ? rect.maxX : rect.minX, y: rect.midY),
            end: CGPoint(x: highlightRightEdge ? rect.maxX - edgeGlowW : rect.minX + edgeGlowW, y: rect.midY),
            options: []
        )
        ctx.restoreGState()
        ctx.restoreGState()

        // Crisp bezel stroke
        ctx.setStrokeColor(CGColor(red: 0.65, green: 0.80, blue: 0.96, alpha: 0.34))
        ctx.setLineWidth(s * 0.008)
        ctx.addPath(path)
        ctx.strokePath()

        // Bright cyan seam border bar on the shared vertical overlap
        let overlapMinY = max(leftRect.minY, rightRect.minY) + r * 0.45
        let overlapMaxY = min(leftRect.maxY, rightRect.maxY) - r * 0.45
        let barW = s * 0.011
        let barX = highlightRightEdge ? rect.maxX - barW * 0.5 : rect.minX - barW * 0.5
        let barRect = CGRect(x: barX, y: overlapMinY, width: barW, height: overlapMaxY - overlapMinY)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barW * 0.5, cornerHeight: barW * 0.5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.24, green: 0.94, blue: 1.0, alpha: 0.96))
        ctx.addPath(barPath)
        ctx.fillPath()
    }

    drawDisplayPanel(leftRect, highlightRightEdge: true)
    drawDisplayPanel(rightRect, highlightRightEdge: false)

    // Laser-sharp horizontal alignment line spanning both displays across the bezel!
    let lineY = tileRect.midY
    let lineStartX = leftRect.minX - tileRect.width * 0.03
    let lineEndX = rightRect.maxX + tileRect.width * 0.03

    // Wide soft cyan aura
    let auraH = s * 0.052
    ctx.setFillColor(CGColor(red: 0.20, green: 0.90, blue: 1.0, alpha: 0.26))
    let auraRect = CGRect(x: lineStartX, y: lineY - auraH * 0.5, width: lineEndX - lineStartX, height: auraH)
    ctx.addPath(CGPath(roundedRect: auraRect, cornerWidth: auraH * 0.5, cornerHeight: auraH * 0.5, transform: nil))
    ctx.fillPath()

    // Crisp optical dark casing
    let casingH = s * 0.026
    ctx.setFillColor(CGColor(red: 0.02, green: 0.04, blue: 0.08, alpha: 0.78))
    let casingRect = CGRect(x: lineStartX, y: lineY - casingH * 0.5, width: lineEndX - lineStartX, height: casingH)
    ctx.addPath(CGPath(roundedRect: casingRect, cornerWidth: casingH * 0.5, cornerHeight: casingH * 0.5, transform: nil))
    ctx.fillPath()

    // Luminous ice-white / cyan core
    let coreH = s * 0.014
    ctx.setFillColor(CGColor(red: 0.93, green: 0.99, blue: 1.0, alpha: 1.0))
    let coreRect = CGRect(x: lineStartX, y: lineY - coreH * 0.5, width: lineEndX - lineStartX, height: coreH)
    ctx.addPath(CGPath(roundedRect: coreRect, cornerWidth: coreH * 0.5, cornerHeight: coreH * 0.5, transform: nil))
    ctx.fillPath()

    // Center diamond node right in the bezel gap
    let dR = s * 0.026
    let diamond = CGMutablePath()
    diamond.move(to: CGPoint(x: seamX, y: lineY + dR))
    diamond.addLine(to: CGPoint(x: seamX + dR, y: lineY))
    diamond.addLine(to: CGPoint(x: seamX, y: lineY - dR))
    diamond.addLine(to: CGPoint(x: seamX - dR, y: lineY))
    diamond.closeSubpath()
    ctx.setFillColor(CGColor(red: 0.24, green: 0.95, blue: 1.0, alpha: 1.0))
    ctx.addPath(diamond)
    ctx.fillPath()

    let dInner = dR * 0.45
    let innerDiamond = CGMutablePath()
    innerDiamond.move(to: CGPoint(x: seamX, y: lineY + dInner))
    innerDiamond.addLine(to: CGPoint(x: seamX + dInner, y: lineY))
    innerDiamond.addLine(to: CGPoint(x: seamX, y: lineY - dInner))
    innerDiamond.addLine(to: CGPoint(x: seamX - dInner, y: lineY))
    innerDiamond.closeSubpath()
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.addPath(innerDiamond)
    ctx.fillPath()

    // Inner glass rim highlight
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.14))
    ctx.setLineWidth(s * 0.008)
    ctx.addPath(tilePath)
    ctx.strokePath()

    ctx.restoreGState()
    return ctx.makeImage()!
}

func savePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "BezelLineIcon", code: 1)
    }
    try data.write(to: url)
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
    let img = renderIcon(size: px)
    try savePNG(img, to: iconsetDir.appendingPathComponent(name))
    if px == 512 && name == "icon_512x512.png" {
        try savePNG(img, to: docsDir.appendingPathComponent("icon.png"))
    }
}

let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
try? fileManager.removeItem(at: iconsetDir)
print("Generated \(icnsURL.path) and \(docsDir.appendingPathComponent("icon.png").path)")
