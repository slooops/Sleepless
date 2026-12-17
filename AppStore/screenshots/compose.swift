// Builds the Mac App Store screenshots (2880×1800) from the raw captures in raw/.
// Each shot cuts the Sleepless menu bar pill and its menu out of a capture, so no other
// apps' icons show, and sets them on a background with a headline.
// Run from this folder:  swift compose.swift
import AppKit

struct Shot {
    let raw: String, out: String
    let pill: NSRect, menu: NSRect       // in the raw capture, top-left origin, pixels
    let title: String, subtitle: String
    let light: Bool
}

let shots = [
    Shot(raw: "menu-dark-30min", out: "1-one-click",
         pill: NSRect(x: 63, y: 12, width: 164, height: 42), menu: NSRect(x: 55, y: 68, width: 435, height: 545),
         title: "Keep your Mac awake.", subtitle: "Pick how long from the menu bar and it starts right away.", light: false),
    Shot(raw: "menu-dark-infinite", out: "2-forever",
         pill: NSRect(x: 67, y: 12, width: 76, height: 42), menu: NSRect(x: 59, y: 68, width: 434, height: 544),
         title: "Or keep it awake for good.", subtitle: "Choose Infinite and it stays on until you say stop.", light: false),
    Shot(raw: "menu-light-30min", out: "3-light-mode",
         pill: NSRect(x: 87, y: 12, width: 169, height: 42), menu: NSRect(x: 79, y: 68, width: 435, height: 545),
         title: "Tiny, native, private.", subtitle: "No accounts, no tracking, no internet. Just a moon in your menu bar.", light: true),
]

let W: CGFloat = 2880, H: CGFloat = 1800, scale: CGFloat = 2

func color(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}

for shot in shots {
    let src = NSImage(contentsOfFile: "raw/\(shot.raw).png")!
    let srcRep = src.representations[0]
    let srcH = CGFloat(srcRep.pixelsHigh)
    src.size = NSSize(width: srcRep.pixelsWide, height: srcRep.pixelsHigh)   // 1 point per pixel

    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high

    // Background
    let bg = shot.light ? NSGradient(colors: [color(0xEEE9FA), color(0xCFC8EE)])! : NSGradient(colors: [color(0x2C2F6E), color(0x111230)])!
    bg.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -60)

    // Where the cut-out goes: right side, vertically centred
    let top = min(shot.pill.minY, shot.menu.minY), bottom = max(shot.pill.maxY, shot.menu.maxY)
    let left = min(shot.pill.minX, shot.menu.minX), right = max(shot.pill.maxX, shot.menu.maxX)
    let groupW = (right - left) * scale, groupH = (bottom - top) * scale
    let origin = NSPoint(x: W - 300 - groupW, y: (H - groupH) / 2)
    // Map a raw-capture rect (top-left origin) to the canvas.
    func place(_ r: NSRect) -> NSRect {
        NSRect(x: origin.x + (r.minX - left) * scale, y: origin.y + (bottom - r.maxY) * scale, width: r.width * scale, height: r.height * scale)
    }

    // Warm glow behind the menu
    let glowCenter = NSPoint(x: place(shot.menu).midX, y: place(shot.menu).midY)
    NSGradient(colors: [color(0xF2B880, shot.light ? 0.35 : 0.22), color(0xF2B880, 0)])!
        .draw(fromCenter: glowCenter, radius: 0, toCenter: glowCenter, radius: 1100, options: [])

    let pillPath = NSBezierPath(roundedRect: place(shot.pill), xRadius: 21 * scale, yRadius: 21 * scale)
    let menuPath = NSBezierPath(roundedRect: place(shot.menu), xRadius: 23 * scale, yRadius: 23 * scale)

    // Soft shadow under the menu
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(shot.light ? 0.25 : 0.5)
    shadow.shadowBlurRadius = 80
    shadow.shadowOffset = NSSize(width: 0, height: -30)
    shadow.set()
    color(0x000000, 0.9).setFill()
    menuPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // The cut-out itself: the whole capture, clipped to the pill and the menu
    NSGraphicsContext.saveGraphicsState()
    let clip = NSBezierPath()
    clip.append(pillPath)
    clip.append(menuPath)
    clip.addClip()
    src.draw(in: NSRect(x: origin.x - left * scale, y: origin.y - (srcH - bottom) * scale,
                        width: src.size.width * scale, height: srcH * scale))
    NSGraphicsContext.restoreGraphicsState()

    // Headline and subtitle, left side
    let textColor = shot.light ? color(0x1B1C3A) : color(0xF4F1FB)
    let para = NSMutableParagraphStyle()
    para.lineSpacing = 8
    let title = NSAttributedString(string: shot.title, attributes: [
        .font: NSFont.systemFont(ofSize: 128, weight: .bold), .foregroundColor: textColor, .paragraphStyle: para])
    let sub = NSAttributedString(string: shot.subtitle, attributes: [
        .font: NSFont.systemFont(ofSize: 60, weight: .regular), .foregroundColor: textColor.withAlphaComponent(0.7), .paragraphStyle: para])
    let textW: CGFloat = origin.x - 300 - 160
    let titleH = title.boundingRect(with: NSSize(width: textW, height: 2000), options: .usesLineFragmentOrigin).height
    let subH = sub.boundingRect(with: NSSize(width: textW, height: 2000), options: .usesLineFragmentOrigin).height
    let gap: CGFloat = 48
    let blockTop = (H + titleH + gap + subH) / 2
    title.draw(with: NSRect(x: 300, y: blockTop - titleH, width: textW, height: titleH), options: .usesLineFragmentOrigin)
    sub.draw(with: NSRect(x: 300, y: blockTop - titleH - gap - subH, width: textW, height: subH), options: .usesLineFragmentOrigin)

    // App Store screenshots must not have transparency
    let data = rep.representation(using: .png, properties: [:])!
    let flat = NSBitmapImageRep(data: data)!
    try! flat.representation(using: .jpeg, properties: [.compressionFactor: 0.92])!
        .write(to: URL(fileURLWithPath: "\(shot.out).jpg"))
    print("wrote \(shot.out).jpg")
}
