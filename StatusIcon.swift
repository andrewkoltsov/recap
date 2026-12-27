import AppKit

// The state shown in the menu bar.
extension Recap {
  func refresh() {
    guard let button = status?.button else { return }
    let active = recorder != nil && !transitioning
    if active || store.current != nil {
      if timer == nil {
        let clock = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        clock.tolerance = 0.08
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
      }
    } else {
      timer?.invalidate()
      timer = nil
    }
    if !active { indicator.hide(from: status) }
    var title = ""
    var hint = tr(.idle)
    // Colour of the badge on the wave.
    var badge: NSColor?
    if transitioning {
      badge = .systemGray
      hint = tr(.transition)
    } else if let r = recorder {
      let time = RecordingFace.duration(Int(r.elapsed))
      let levels = r.indicators()
      checkDisk()
      warning =
        r.microphoneStuck
        ? tr(.microphoneStuck)
        : levels.contains(tr(.noData)) ? tr(.checkSources) : diskLow ? tr(.diskLow) : nil
      let line = tr(.levels, levels[0], levels[1])
      let help = tr(.stopHint) + (hasShortcut ? tr(.stopKey) : "")
      let label = "Recap · " + tr(.recordingHint) + time
      hint = [label, help, warning, line].compactMap { $0 }.joined(separator: "\n")
      // The compact icon has no timer, so the menu always shows it.
      indicatorItem?.title = time + "    " + line
      warningItem?.title = warning ?? ""
      warningItem?.isHidden = warning == nil
      indicator.show(
        indicator.choose(
          time, warning: warning != nil, room: smoke ? nil : RecordingFace.room(for: status),
          visible: smoke || RecordingIndicator.visible(status)),
        on: status, button: button)
      if button.toolTip != hint {
        button.toolTip = hint
        button.setAccessibilityLabel(label)
        button.setAccessibilityHelp(help + " " + line)
      }
      return
    } else if let dir = store.current {
      let percent = Int(dir.child(".progress").value ?? "") ?? 0
      title = " \(percent)%"
      hint = tr(.local)
      progressItem?.title = tr(.progress, percent)
    } else if let progress = models.badge {
      title = progress
      hint = models.label
    } else if let message = lastFailure ?? models.failure {
      badge = .systemOrange
      hint = UI.message(message)
    } else if store.ready {
      badge = .systemGreen
      hint = tr(.ready)
    }
    button.image = RecordingFace.icon(badge, hint)
    // Same width as the compact recording icon, so starting never moves the neighbours.
    status.length = title.isEmpty ? RecordingFace.glyph : NSStatusItem.variableLength
    button.title = title
    button.toolTip = hint
    button.setAccessibilityLabel(hint)
    button.setAccessibilityHelp(nil)
  }
}
