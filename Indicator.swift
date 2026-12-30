import AppKit
import QuartzCore

// The wave is always there. A badge on top of it shows the state. Drawing is shared
// with the offscreen preview. All dimensions are in points.
struct RecordingFace: Equatable {
  // The compact icon takes exactly the space of the idle wave.
  enum Style: Int, CaseIterable { case full, compact }
  static let glyph: CGFloat = 22
  static let badge = CGPoint(x: 16.5, y: 4.5)
  let timer: String
  let warning: Bool
  var style = Style.full
  static let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
  static let textX: CGFloat = 26
  static func duration(_ time: Int) -> String {
    if time < 3600 { return String(format: "%02d:%02d", time / 60, time % 60) }
    return String(format: "%d:%02d:%02d", time / 3600, time / 60 % 60, time % 60)
  }
  var size: NSSize { (timer as NSString).size(withAttributes: [.font: Self.font]) }
  var width: CGFloat {
    style == .compact ? Self.glyph : Self.textX + ceil(size.width) + (warning ? 18 : 0) + 2
  }
  // The menu bar adds 16 pt around a status item. An item that crosses the notch
  // is hidden whole. During capture macOS hid one that still had 7 pt to spare, so
  // keep a reserve.
  static let padding: CGFloat = 16
  static let reserve: CGFloat = 24
  // The system capture indicator. It stands to our left while both fit. Otherwise it
  // moves to our right, takes this much of our room and may push us off screen.
  static let system: CGFloat = 48
  static func fitting(
    _ timer: String, warning: Bool, room: CGFloat?, current: Style?, limit: CGFloat? = nil
  ) -> RecordingFace {
    var face = RecordingFace(timer: timer, warning: warning)
    guard let room else { return face }
    let need = face.width + padding + reserve + (current == .full ? 0 : system)
    // After a failed attempt wait for clearly more room than there was then.
    if room < need || (current != .full && limit.map { room < $0 + 12 } ?? false) {
      face.style = .compact
    }
    return face
  }
  // Space from the notch to the right edge of the item. No limit on a display without a notch.
  static func room(for item: NSStatusItem) -> CGFloat? {
    guard let window = item.button?.window else { return nil }
    let edge = window.frame.maxX
    let screen =
      NSScreen.screens.first {
        $0.frame.minX < edge && edge <= $0.frame.maxX && $0.frame.minY < window.frame.midY
          && window.frame.midY <= $0.frame.maxY
      } ?? window.screen
    guard let area = screen?.auxiliaryTopRightArea else { return nil }
    return edge - area.minX
  }
  static func red(_ dark: Bool) -> NSColor {
    dark
      ? NSColor(srgbRed: 1, green: 0.30, blue: 0.29, alpha: 1)
      : NSColor(srgbRed: 0.88, green: 0.06, blue: 0.13, alpha: 1)
  }
  static func halo(_ y: CGFloat) -> CGRect {
    CGRect(x: badge.x - 6, y: y + badge.y - 6, width: 12, height: 12)
  }
  static func amber(_ dark: Bool) -> NSColor {
    dark ? .systemYellow : NSColor(srgbRed: 1, green: 0.69, blue: 0.06, alpha: 1)
  }
  // The Recap mark: a bracket that opens onto the wave. Outlines to fill, centred on
  // y = 0. Icon.swift draws the app icon from the same shapes.
  static let mark: [CGPath] = {
    let bracket = CGMutablePath()
    bracket.addLines(between: [
      CGPoint(x: 6, y: 7), CGPoint(x: 3, y: 7), CGPoint(x: 2, y: 6),
      CGPoint(x: 2, y: -6), CGPoint(x: 3, y: -7), CGPoint(x: 6, y: -7),
    ])
    let bars: [(x: CGFloat, height: CGFloat, dy: CGFloat)] = [
      (6, 7, 0), (9, 12, 0), (13, 11, -1.5), (16.5, 8, -1), (20, 5, -0.5),
    ]
    let outline = bracket.copy(
      strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 10)
    return [outline]
      + bars.map { bar in
        CGPath(
          roundedRect: CGRect(
            x: bar.x - 1, y: bar.dy - bar.height / 2, width: 2, height: bar.height),
          cornerWidth: 1, cornerHeight: 1, transform: nil)
      }
  }()
  static func drawWave(y: CGFloat, ink: NSColor, badge color: NSColor?) {
    let dot = halo(y).insetBy(dx: 1.5, dy: 1.5)
    NSGraphicsContext.saveGraphicsState()
    if color != nil {
      // A gap around the badge keeps it apart from the mark.
      let clip = NSBezierPath(rect: NSRect(x: 0, y: y - 11, width: glyph, height: 22))
      clip.appendOval(in: dot.insetBy(dx: -1.5, dy: -1.5))
      clip.windingRule = .evenOdd
      clip.addClip()
    }
    ink.setFill()
    if let context = NSGraphicsContext.current?.cgContext {
      context.translateBy(x: 0, y: y)
      for shape in mark { context.addPath(shape) }
      context.fillPath()
    }
    NSGraphicsContext.restoreGraphicsState()
    if let color {
      color.setFill()
      NSBezierPath(ovalIn: dot).fill()
    }
  }
  // Every state except recording. A plain wave is a template image.
  static func icon(_ badge: NSColor?, _ description: String) -> NSImage {
    let image = NSImage(size: NSSize(width: glyph, height: 22), flipped: false) { _ in
      let dark =
        NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      drawWave(
        y: 11, ink: badge == nil ? .black : dark ? .white : NSColor(white: 0.07, alpha: 1),
        badge: badge)
      return true
    }
    image.isTemplate = badge == nil
    image.accessibilityDescription = description
    return image
  }
  func draw(y: CGFloat, dark: Bool) {
    let ink: NSColor = dark ? .white : NSColor(white: 0.07, alpha: 1)
    // There is no space for a warning sign in the compact icon, so the wave turns amber.
    Self.drawWave(
      y: y, ink: warning && style == .compact ? Self.amber(dark) : ink, badge: Self.red(dark))
    guard style == .full else { return }
    (timer as NSString).draw(
      at: NSPoint(x: Self.textX, y: y - ceil(size.height) / 2),
      withAttributes: [.font: Self.font, .foregroundColor: ink])
    if warning {
      let x = width - 8
      Self.amber(dark).setFill()
      let triangle = NSBezierPath()
      triangle.move(to: NSPoint(x: x, y: y + 7))
      triangle.line(to: NSPoint(x: x - 7, y: y - 6))
      triangle.line(to: NSPoint(x: x + 7, y: y - 6))
      triangle.close()
      triangle.fill()
      NSColor.black.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: x - 1, y: y - 1, width: 2, height: 5), xRadius: 1, yRadius: 1
      ).fill()
      NSBezierPath(ovalIn: NSRect(x: x - 1, y: y - 4, width: 2, height: 2)).fill()
    }
  }
}

final class RecordingIndicator: NSView {
  private let halo = CALayer()
  private(set) var face: RecordingFace?
  private var lastRoom: CGFloat?
  private var movedAt = 0.0
  // Room of the compact icon after the timer had to go.
  private var limit: CGFloat?
  private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
  var pulsing: Bool { halo.animation(forKey: "pulse") != nil }
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    autoresizingMask = [.width, .height]
    setAccessibilityElement(false)
    halo.cornerRadius = 6
    layer?.addSublayer(halo)
  }
  required init?(coder: NSCoder) { fatalError() }
  // The entire item, including the moving halo, belongs to the status button.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) { face?.draw(y: bounds.midY, dark: dark) }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
    needsLayout = true
  }
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    halo.bounds = CGRect(x: 0, y: 0, width: 12, height: 12)
    halo.position = CGPoint(
      x: RecordingFace.badge.x, y: bounds.midY + RecordingFace.badge.y)
    halo.backgroundColor = RecordingFace.red(dark).withAlphaComponent(0.24).cgColor
    CATransaction.commit()
  }
  func setMotion(reduced: Bool) {
    if reduced || face == nil {
      if pulsing { halo.removeAnimation(forKey: "pulse") }
    } else if !pulsing {
      // Only the translucent ring changes size. The solid 9 pt centre never fades.
      let pulse = CABasicAnimation(keyPath: "transform.scale")
      pulse.fromValue = 0.72
      pulse.toValue = 1.0
      pulse.duration = 0.95
      pulse.autoreverses = true
      pulse.repeatCount = .infinity
      pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      halo.add(pulse, forKey: "pulse")
    }
  }
  // Right after a resize the window briefly reports a stale position. Change style
  // only once the edge has stayed put, or the icon could flicker between widths.
  func choose(
    _ timer: String, warning: Bool, room: CGFloat?, visible: Bool = true,
    now: Double = ProcessInfo.processInfo.systemUptime
  ) -> RecordingFace {
    if room != lastRoom {
      lastRoom = room
      movedAt = now
    }
    if let face, now - movedAt < 0.4 {
      return RecordingFace(timer: timer, warning: warning, style: face.style)
    }
    if face?.style == .compact, limit == .infinity { limit = room }
    var next = RecordingFace.fitting(
      timer, warning: warning, room: room, current: face?.style, limit: limit)
    // The exact limit is up to macOS, so trust the result over the arithmetic. Far
    // from the notch an item is off screen for other reasons, e.g. full screen.
    if let face, let room, !visible, now - movedAt >= 0.9,
      room < face.width + RecordingFace.padding + 60
    {
      next.style = .compact
    }
    if face?.style == .full, next.style == .compact {
      limit = .infinity
      movedAt = now
    }
    return next
  }
  // Metadata of our own window only.
  static func visible(_ item: NSStatusItem) -> Bool {
    guard let window = item.button?.window, window.windowNumber > 0 else { return true }
    let list = CGWindowListCopyWindowInfo(
      [.optionIncludingWindow], CGWindowID(window.windowNumber)) as? [[String: Any]]
    guard let info = list?.first else { return true }
    return info[kCGWindowIsOnscreen as String] as? Bool ?? false
  }
  func show(_ next: RecordingFace, on item: NSStatusItem, button: NSStatusBarButton) {
    if superview == nil {
      button.image = nil
      button.title = ""
      button.addSubview(self)
    }
    if face != next {
      face = next
      if item.length != next.width { item.length = next.width }
      frame = button.bounds
      needsDisplay = true
      needsLayout = true
    }
    setMotion(reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }
  func hide(from item: NSStatusItem) {
    guard face != nil else { return }
    face = nil
    limit = nil
    lastRoom = nil
    setMotion(reduced: true)
    removeFromSuperview()
    item.length = NSStatusItem.variableLength
  }
}
