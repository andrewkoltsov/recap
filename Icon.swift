import AppKit

// The app icon at every size, drawn with the mark from the menu bar.
// CONTRIBUTING.md has the commands that turn the output into Recap.icns.
@main struct Icon {
  static func main() throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    for size in [16, 32, 128, 256, 512] {
      for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        try png(size * scale).write(
          to: dir.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
      }
    }
  }
  static func png(_ n: Int) -> Data {
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = ctx
    let ratio = CGFloat(n) / 1024
    ctx.cgContext.scaleBy(x: ratio, y: ratio)
    let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
    let path = NSBezierPath(roundedRect: rect, xRadius: 188, yRadius: 188)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24 * ratio
    shadow.shadowOffset = NSSize(width: 0, height: -14 * ratio)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(
      starting: NSColor(srgbRed: 0.03, green: 0.10, blue: 0.16, alpha: 1),
      ending: NSColor(srgbRed: 0.13, green: 0.23, blue: 0.34, alpha: 1))!.draw(in: path, angle: 70)
    NSColor.white.withAlphaComponent(0.16).setStroke()
    path.lineWidth = 6
    path.stroke()
    // One menu bar point is 30 units here. The middle of the mark is at x = 11.
    var place = CGAffineTransform(translationX: 512 - 11 * 30, y: 498).scaledBy(x: 30, y: 30)
    for shape in RecordingFace.mark {
      let shape = shape.copy(using: &place)!
      NSGraphicsContext.saveGraphicsState()
      ctx.cgContext.addPath(shape)
      ctx.cgContext.clip()
      NSGradient(
        starting: NSColor(srgbRed: 0.2, green: 0.81, blue: 0.77, alpha: 1),
        ending: NSColor(srgbRed: 0.85, green: 1, blue: 0.96, alpha: 1))!.draw(
          in: shape.boundingBoxOfPath, angle: 90)
      NSGraphicsContext.restoreGraphicsState()
    }
    NSColor(srgbRed: 1, green: 0.34, blue: 0.29, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 676, y: 670, width: 140, height: 140)).fill()
    NSGraphicsContext.current = nil
    return bitmap.representation(using: .png, properties: [:])!
  }
}
