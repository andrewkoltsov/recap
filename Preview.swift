import AppKit

// Two appearances, every state and both widths, rendered directly from the menu drawing code, without a screen capture.
@main struct Preview {
  static func main() throws {
    _ = NSApplication.shared
    let size = NSSize(width: 450, height: 86)
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 3,
      pixelsHigh: Int(size.height) * 3, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    for dark in [false, true] {
      let y: CGFloat = dark ? 20 : 66
      NSColor(white: dark ? 0.135 : 0.945, alpha: 1).setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 0, y: y - 20, width: size.width, height: 40), xRadius: 10,
        yRadius: 10
      ).fill()
      var x: CGFloat = 16
      func cell(_ width: CGFloat, _ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        context.cgContext.translateBy(x: x, y: y - 11)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        x += width + 14
      }
      let ink: NSColor = dark ? .white : NSColor(white: 0.07, alpha: 1)
      for badge in [nil, NSColor.systemGray, .systemGreen, .systemOrange] {
        cell(RecordingFace.glyph) { RecordingFace.drawWave(y: 11, ink: ink, badge: badge) }
      }
      for warning in [false, true] {
        for style in RecordingFace.Style.allCases.reversed() {
          let face = RecordingFace(
            timer: RecordingFace.duration(768), warning: warning, style: style)
          cell(face.width) {
            face.draw(y: 11, dark: dark)
            RecordingFace.red(dark).withAlphaComponent(0.24).setFill()
            NSBezierPath(ovalIn: RecordingFace.halo(11)).fill()
          }
        }
      }
      precondition(x < size.width)
    }
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: CommandLine.arguments[1]))
  }
}
