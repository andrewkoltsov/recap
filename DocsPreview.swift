import AppKit

// README artwork, drawn natively from the real icon, status item and menu labels.
// The conversation is invented. Nothing is captured from the screen.
//   swiftc Indicator.swift Language.swift DocsPreview.swift -o preview && ./preview docs
@main struct DocsPreview {
  static func main() throws {
    guard CommandLine.arguments.count == 2 else { fatalError("Usage: preview <output folder>") }
    guard let icon = NSImage(contentsOfFile: "Recap.icns") else {
      fatalError("Run from the folder that contains Recap.icns")
    }
    let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func save(_ name: String, _ artwork: Artwork) throws {
      try artwork.png().write(to: folder.appendingPathComponent(name))
    }
    try save("recap.png", Artwork(ru: false, icon: icon))
    try save("recap-ru.png", Artwork(ru: true, icon: icon))
    // 960x480 pt drawn at 4/3 gives exactly 1280x640 px. Everything is still vector
    // drawing at the final resolution, only the background grows.
    try save(
      "social.png", Artwork(ru: false, icon: icon, scale: 1280 / 960, density: 1, bleed: 15))
  }
}

private func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

// Positions are measured from the top of the canvas. The context itself is not
// flipped because RecordingFace expects y to grow upwards.
private struct Artwork {
  static let size = NSSize(width: 960, height: 450)
  static let left: CGFloat = 50
  static let columnWidth: CGFloat = 468
  let ru: Bool
  let icon: NSImage
  // Pixels per canvas point, and the pixel density recorded in the file.
  let scale: CGFloat
  let density: CGFloat
  let space = CGColorSpace(name: CGColorSpace.sRGB)!
  let ctx: CGContext

  // The bleed adds background above and below the canvas, in points.
  init(
    ru: Bool, icon: NSImage, scale: CGFloat = 2, density: CGFloat = 2, bleed: CGFloat = 0
  ) {
    self.ru = ru
    self.icon = icon
    self.scale = scale
    self.density = density
    let pixelsWide = Int((Self.size.width * scale).rounded())
    let pixelsHigh = Int(((Self.size.height + bleed * 2) * scale).rounded())
    ctx = CGContext(
      data: nil, width: pixelsWide, height: pixelsHigh, bitsPerComponent: 8, bytesPerRow: 0,
      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: 0, y: bleed)
  }

  func png() -> Data {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    ctx.interpolationQuality = .high
    background()
    waves()
    story()
    statusItem()
    menu()
    NSGraphicsContext.restoreGraphicsState()
    let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    bitmap.size = NSSize(
      width: CGFloat(ctx.width) / density, height: CGFloat(ctx.height) / density)
    return bitmap.representation(using: .png, properties: [:])!
  }

  // MARK: Helpers

  func label(_ phrase: Phrase) -> String { ru ? phrase.values.ru : phrase.values.en }
  func rect(_ x: CGFloat, _ top: CGFloat, _ width: CGFloat, _ height: CGFloat) -> NSRect {
    NSRect(x: x, y: Self.size.height - top - height, width: width, height: height)
  }
  func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
  }
  func gradient(_ stops: [(NSColor, CGFloat)]) -> CGGradient {
    CGGradient(
      colorsSpace: space, colors: stops.map { $0.0.cgColor } as CFArray,
      locations: stops.map { $0.1 })!
  }
  func width(_ text: String, _ font: NSFont) -> CGFloat {
    (text as NSString).size(withAttributes: [.font: font]).width
  }
  // Draws one line with an exact baseline and returns its right edge.
  @discardableResult func text(
    _ string: String, _ font: NSFont, _ color: NSColor, x: CGFloat, baseline: CGFloat
  ) -> CGFloat {
    (string as NSString).draw(
      with: NSRect(x: x, y: Self.size.height - baseline, width: 0, height: 0), options: [],
      attributes: [.font: font, .foregroundColor: color], context: nil)
    return x + width(string, font)
  }
  // The largest size, up to the requested one, at which every line fits.
  func fitting(
    _ lines: [String], _ size: CGFloat, _ weight: NSFont.Weight, _ limit: CGFloat
  ) -> NSFont {
    var size = size
    var font = NSFont.systemFont(ofSize: size, weight: weight)
    while lines.contains(where: { width($0, font) > limit }) {
      size -= 0.5
      font = .systemFont(ofSize: size, weight: weight)
    }
    return font
  }

  // MARK: Background

  func background() {
    ctx.drawLinearGradient(
      gradient([(rgb(0x061120), 0), (rgb(0x08233A), 0.52), (rgb(0x0B4D59), 1)]),
      start: CGPoint(x: 120, y: Self.size.height), end: CGPoint(x: 860, y: 0),
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  }
  func waves() {
    // A narrow band under the samples that fans out behind the menu. Left of `turn`
    // the threads stay between 10 and 66 pt from the bottom, the samples end at 80.
    let start: CGFloat = 120
    let turn: CGFloat = 560
    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    let count = 24
    for i in 0..<count {
      let t = CGFloat(i) / CGFloat(count - 1)
      let path = NSBezierPath()
      for x in stride(from: start, through: Self.size.width + 4, by: 3) {
        let u: CGFloat = (x - start) / (Self.size.width - start)
        let v: CGFloat = max(0, min(1, (x - turn) / (Self.size.width - turn)))
        let rise: CGFloat = v * v * (3 - 2 * v)
        let drift: CGFloat = sin(u * 3 * CGFloat.pi) * 4
        let phase: CGFloat = u * 4.6 * CGFloat.pi + t * 2.6
        let ripplePhase: CGFloat = u * 7.4 * CGFloat.pi - t * 3.2
        let middle: CGFloat = 38 + drift + (t - 0.5) * 22 + rise * t * 130
        let offset: CGFloat = sin(phase) * (9 + 9 * rise) + sin(ripplePhase) * 4
        let point = NSPoint(x: x, y: middle + offset)
        if path.isEmpty { path.move(to: point) } else { path.line(to: point) }
      }
      path.lineWidth = 0.9
      path.lineJoinStyle = .round
      rgb(0x6FF0D0, 0.20 + 0.36 * sin(t * .pi)).setStroke()
      path.stroke()
    }
    // Fade the finished curves into the background on the left.
    ctx.setBlendMode(.destinationIn)
    ctx.drawLinearGradient(
      gradient([(rgb(0xFFFFFF, 0), 0), (rgb(0xFFFFFF, 0.6), 0.3), (rgb(0xFFFFFF), 1)]),
      start: CGPoint(x: start, y: 0), end: CGPoint(x: Self.size.width, y: 0),
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.endTransparencyLayer()
    ctx.restoreGState()
  }

  // MARK: Left column

  func story() {
    icon.draw(
      in: rect(Self.left, 58, 78, 78), from: .zero, operation: .sourceOver, fraction: 1)
    let title = NSFont.systemFont(ofSize: 50, weight: .bold)
    text("Recap", title, .white, x: Self.left + 94, baseline: 97 + title.capHeight / 2)

    let tagline = ru ? "Расшифровка звонков на Mac" : "Call transcripts on your Mac"
    text(
      tagline, fitting([tagline], 27, .semibold, Self.columnWidth), rgb(0xF2FAFB),
      x: Self.left, baseline: 192)

    let samples = [
      (
        "00:12", ru ? "Я · Микрофон" : "Me · Microphone",
        ru
          ? "Давай проверим pull request перед релизом."
          : "Let’s check the pull request before release."
      ),
      (
        "00:17", ru ? "Остальные · Системный звук" : "Others · System audio",
        "I’ll run the integration tests now."
      ),
    ]
    let inset: CGFloat = 17
    let body = fitting(samples.map { $0.2 }, 19, .regular, Self.columnWidth - inset)
    let time = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .semibold)
    let speaker = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    for (i, sample) in samples.enumerated() {
      let top = 238 + CGFloat(i) * 78
      rgb(0x2FB9AE).setFill()
      rounded(rect(Self.left, top, 2.5, 54), 1.25).fill()
      let x = Self.left + inset
      let end = text(sample.0, time, rgb(0x7CF0D0), x: x, baseline: top + 14)
      text(sample.1, speaker, rgb(0xA9D9D3), x: end + 11, baseline: top + 14)
      text(sample.2, body, .white, x: x, baseline: top + 44)
    }
  }

  // MARK: Right column

  static let panelX: CGFloat = 558
  static let panelTop: CGFloat = 76
  static let panelWidth: CGFloat = 350

  func statusItem() {
    let face = RecordingFace(timer: RecordingFace.duration(768), warning: false)
    let zoom: CGFloat = 1.25
    let padding: CGFloat = 12
    let width = face.width * zoom + padding * 2
    let pill = rect(Self.panelX + Self.panelWidth - width, 32, width, 34)
    rgb(0xFFFFFF, 0.20).setFill()
    rounded(pill, 9).fill()
    ctx.saveGState()
    ctx.translateBy(x: pill.minX + padding, y: pill.midY)
    ctx.scaleBy(x: zoom, y: zoom)
    face.draw(y: 0, dark: true)
    RecordingFace.red(true).withAlphaComponent(0.24).setFill()
    NSBezierPath(ovalIn: RecordingFace.halo(0)).fill()
    ctx.restoreGState()
  }

  enum Glyph { case stop, chip, clock, globe, sparkle, gear, power }
  enum Trailing { case none, submenu, shortcut }
  struct Row {
    let title: String
    var glyph: Glyph?
    var trailing = Trailing.none
    var enabled = true
    var bold = false
  }

  // Same order as menuNeedsUpdate in MainMenu.swift while a recording is running.
  func menu() {
    let groups: [[Row]] = [
      [
        Row(title: label(.stop), glyph: .stop, trailing: .shortcut, bold: true),
        Row(title: label(.bothSources), enabled: false),
        Row(title: label(.modelsPrefix) + "Parakeet Ultra", glyph: .chip, trailing: .submenu),
      ],
      [
        Row(title: label(.history), glyph: .clock, trailing: .submenu),
        Row(title: label(.language), glyph: .globe, trailing: .submenu),
        Row(title: label(.echoToggle)),
        Row(title: label(.analysisMenu), glyph: .sparkle, trailing: .submenu),
        Row(title: label(.privacy), glyph: .gear, trailing: .submenu),
        Row(title: label(.quit), glyph: .power),
      ],
    ]
    let rowHeight: CGFloat = 33
    let gap: CGFloat = 13
    let padding: CGFloat = 7
    let rows = groups.reduce(0) { $0 + $1.count }
    let height =
      CGFloat(rows) * rowHeight + CGFloat(groups.count - 1) * gap + padding * 2
    let panel = rect(Self.panelX, Self.panelTop, Self.panelWidth, height)
    precondition(panel.minY >= 40, "The menu does not fit the canvas")

    ctx.saveGState()
    // Shadow values are in pixels, they ignore the context transform.
    ctx.setShadow(
      offset: CGSize(width: 0, height: -10 * scale), blur: 28 * scale,
      color: rgb(0x000A12, 0.55).cgColor)
    rgb(0xF6F7F8).setFill()
    rounded(panel, 14).fill()
    ctx.restoreGState()
    rgb(0xFFFFFF, 0.9).setStroke()
    let edge = rounded(panel.insetBy(dx: 0.25, dy: 0.25), 13.75)
    edge.lineWidth = 0.5
    edge.stroke()

    let ink = rgb(0x1C1D1F)
    let titleX = panel.minX + 46
    let right = panel.maxX - 18
    var top = Self.panelTop + padding
    for (i, group) in groups.enumerated() {
      if i > 0 {
        rgb(0x000000, 0.12).setFill()
        rect(panel.minX + 16, top + gap / 2 - 0.5, panel.width - 32, 1).fill()
        top += gap
      }
      for row in group {
        let middle = top + rowHeight / 2
        let y = Self.size.height - middle
        let font = NSFont.systemFont(ofSize: 16, weight: row.bold ? .semibold : .regular)
        let baseline = middle + font.capHeight / 2
        if let glyph = row.glyph {
          draw(glyph, at: NSPoint(x: panel.minX + 26, y: y), ink: ink)
        }
        let end = text(
          row.title, font, row.enabled ? ink : rgb(0x9A9DA1), x: titleX, baseline: baseline)
        var limit = right
        switch row.trailing {
        case .none: break
        case .submenu:
          limit -= 14
          let chevron = NSBezierPath()
          chevron.move(to: NSPoint(x: right - 5, y: y + 4.5))
          chevron.line(to: NSPoint(x: right - 0.5, y: y))
          chevron.line(to: NSPoint(x: right - 5, y: y - 4.5))
          line(chevron, rgb(0x6F7377), 1.7)
        case .shortcut:
          // macOS always lists the modifiers in this order.
          let keys = "⌥⇧⌘R"
          let keyFont = NSFont.systemFont(ofSize: 16)
          let x = right - width(keys, keyFont)
          limit = x - 10
          text(keys, keyFont, rgb(0x85898D), x: x, baseline: baseline)
        }
        precondition(end <= limit, "Too long: \(row.title)")
        top += rowHeight
      }
    }
  }

  // MARK: Icons

  func line(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat = 1.4) {
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
  }
  func square(_ c: NSPoint, _ half: CGFloat) -> NSRect {
    NSRect(x: c.x - half, y: c.y - half, width: half * 2, height: half * 2)
  }
  func draw(_ glyph: Glyph, at c: NSPoint, ink: NSColor) {
    let path = NSBezierPath()
    func segment(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
      path.move(to: NSPoint(x: c.x + x1, y: c.y + y1))
      path.line(to: NSPoint(x: c.x + x2, y: c.y + y2))
    }
    switch glyph {
    case .stop:
      RecordingFace.red(false).setFill()
      NSBezierPath(ovalIn: square(c, 9)).fill()
      NSColor.white.setFill()
      rounded(square(c, 3.3), 1).fill()
      return
    case .chip:
      path.append(rounded(square(c, 5.5), 1.6))
      path.append(rounded(square(c, 2.2), 0.6))
      for d in [CGFloat(-2.8), 0, 2.8] {
        segment(d, 5.5, d, 8)
        segment(d, -5.5, d, -8)
        segment(5.5, d, 8, d)
        segment(-5.5, d, -8, d)
      }
    case .clock:
      path.appendOval(in: square(c, 7.5))
      segment(0, 4.4, 0, 0)
      segment(0, 0, 3.2, -1.9)
    case .globe:
      path.appendOval(in: square(c, 7.5))
      path.appendOval(in: square(c, 7.5).insetBy(dx: 4.2, dy: 0))
      segment(-7.5, 0, 7.5, 0)
    case .sparkle:
      func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let m = NSPoint(x: c.x + x, y: c.y + y)
        let tips: [NSPoint] = [
          NSPoint(x: m.x, y: m.y + r), NSPoint(x: m.x + r, y: m.y),
          NSPoint(x: m.x, y: m.y - r), NSPoint(x: m.x - r, y: m.y),
        ]
        path.move(to: tips[0])
        for i in 1...4 {
          path.curve(to: tips[i % 4], controlPoint1: m, controlPoint2: m)
        }
        path.close()
      }
      star(-1.5, -1, 7)
      star(5.5, 5.5, 3)
      ink.setFill()
      path.fill()
      return
    case .gear:
      path.appendOval(in: square(c, 5.4))
      path.appendOval(in: square(c, 2))
      for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4
        segment(cos(a) * 5.6, sin(a) * 5.6, cos(a) * 7.6, sin(a) * 7.6)
      }
    case .power:
      path.appendArc(withCenter: c, radius: 7, startAngle: 125, endAngle: 55)
      segment(0, 8, 0, 1)
    }
    line(path, ink)
  }
}
