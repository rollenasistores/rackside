// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the repository root: swift scripts/make-icon.swift
import AppKit

func render(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let size = CGFloat(pixels)
    // macOS icons sit inside a margin on a rounded square.
    let inset = size * 0.1
    let tile = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)
    NSGradient(
        starting: NSColor(calibratedRed: 0.13, green: 0.17, blue: 0.24, alpha: 1),
        ending: NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.11, alpha: 1)
    )!.draw(in: shape, angle: -90)

    // Three rack units, each with a status light and a row of vents.
    let unitWidth = tile.width * 0.62
    let unitHeight = tile.height * 0.15
    let gap = tile.height * 0.055
    let left = tile.midX - unitWidth / 2
    let stackHeight = unitHeight * 3 + gap * 2
    let lights: [NSColor] = [
        NSColor(calibratedRed: 0.30, green: 0.85, blue: 0.55, alpha: 1),
        NSColor(calibratedRed: 0.30, green: 0.85, blue: 0.55, alpha: 1),
        NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.25, alpha: 1),
    ]
    for index in 0..<3 {
        let y = tile.midY + stackHeight / 2 - unitHeight - CGFloat(index) * (unitHeight + gap)
        let unit = NSRect(x: left, y: y, width: unitWidth, height: unitHeight)
        NSColor(calibratedWhite: 1, alpha: 0.92).setFill()
        NSBezierPath(roundedRect: unit, xRadius: unitHeight * 0.28, yRadius: unitHeight * 0.28).fill()

        let light = unitHeight * 0.34
        lights[index].setFill()
        NSBezierPath(ovalIn: NSRect(x: unit.minX + unitHeight * 0.36, y: unit.midY - light / 2, width: light, height: light)).fill()

        NSColor(calibratedRed: 0.13, green: 0.17, blue: 0.24, alpha: 0.55).setFill()
        let ventWidth = unitWidth * 0.07
        for vent in 0..<4 {
            let x = unit.maxX - unitHeight * 0.36 - ventWidth - CGFloat(vent) * ventWidth * 1.7
            NSBezierPath(
                roundedRect: NSRect(x: x, y: unit.midY - unitHeight * 0.2, width: ventWidth, height: unitHeight * 0.4),
                xRadius: ventWidth * 0.3, yRadius: ventWidth * 0.3
            ).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Rackside.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try render(points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try render(512).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
print(iconutil.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
