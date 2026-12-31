// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT
// Renders SVG files to PNG with AppKit/CoreGraphics.
// Usage: swift scripts/svg2png.swift <in.svg> <out.png> <pixels> [pixels ...]
import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 4 else {
    FileHandle.standardError.write("usage: svg2png <in.svg> <out.png> <pixels> [pixels ...]\n".data(using: .utf8)!)
    exit(2)
}
let srcURL = URL(fileURLWithPath: args[1])
guard let image = NSImage(contentsOf: srcURL), !image.representations.isEmpty else {
    FileHandle.standardError.write("cannot load \(args[1])\n".data(using: .utf8)!)
    exit(1)
}
let stem = (args[2] as NSString).deletingPathExtension
let ext = (args[2] as NSString).pathExtension.isEmpty ? "png" : (args[2] as NSString).pathExtension
for (i, a) in args[3...].enumerated() {
    guard let px = Int(a), px > 0 else { continue }
    // Preserve the SVG's aspect ratio; square icons stay square.
    let aspect = image.size.width > 0 ? image.size.height / image.size.width : 1
    let ph = max(1, Int((CGFloat(px) * aspect).rounded()))
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: ph,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: ph)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.interpolationQuality = .high
    image.draw(in: CGRect(x: 0, y: 0, width: px, height: ph),
               from: .zero, operation: .sourceOver, fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()
    let out = i == 0 ? "\(stem).\(ext)" : "\(stem)-\(px).\(ext)"
    if let data = rep.representation(using: .png, properties: [:]) {
        try! data.write(to: URL(fileURLWithPath: out))
        print("\(out) \(px)x\(ph)")
    }
}
