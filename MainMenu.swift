import AppKit

final class ActionItem: NSMenuItem {
  private var block: (() -> Void)?
  init(_ title: String, _ symbol: String?, _ block: (() -> Void)?) {
    self.block = block
    super.init(title: title, action: nil, keyEquivalent: "")
    if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    if block != nil {
      target = self
      action = #selector(invoke)
    }
  }
  required init(coder: NSCoder) { fatalError() }
  @objc func invoke() { block?() }
}
extension NSMenu {
  @discardableResult func row(
    _ title: String, _ symbol: String? = nil, _ action: (() -> Void)? = nil
  ) -> NSMenuItem {
    let it = ActionItem(title, symbol, action)
    addItem(it)
    return it
  }
  func section(_ title: String) { addItem(.sectionHeader(title: title)) }
  func divider() { addItem(.separator()) }
}

// Cargo.toml holds the version. build.sh writes it to Info.plist.
var appVersion: String {
  Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
}
var appBuild: String {
  Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
}

// The menu is rebuilt every time it opens.
extension Recap {
  func actions(_ m: NSMenu, _ dir: URL) {
    let file = dir.transcript
    let busy = store.busy(dir) || analysisFolder?.path == dir.path
    if file.exists {
      if !busy, let detail = dir.child("error.txt").value {
        m.row(tr(.errorDetails), "exclamationmark.triangle") {
          self.alert(tr(.processingError), UI.message(detail))
        }
      }
      if analysisTask != nil && analysis.target == .command {
        m.row(tr(.analyzing), "sparkles")
      } else if !busy {
        m.row(analysis.target.action, "sparkles") {
          guard !self.store.busy(dir), self.analysisFolder?.path != dir.path else { return }
          self.analyze(file)
        }.toolTip = analysis.target.hint
      }
      m.row(tr(.copy), "doc.on.doc") {
        Analysis.copy(Bridge.prompt(file))
      }.toolTip = tr(.copyHint)
      m.row(tr(.openTranscript), "doc.text") {
        self.openText(file)
      }
      if busy {
        m.row(tr(.processing))
      } else if let model = models.active {
        m.row(tr(.transcribeWith, model.name), "arrow.clockwise") {
          guard self.analysisFolder?.path != dir.path, !self.store.busy(dir) else { return }
          do { try self.store.redo(dir) } catch {
            self.alert(tr(.processingError), error.localizedDescription)
          }
        }.toolTip = tr(.transcribeHint)
      }
    } else if busy {
      m.row(store.current == dir || store.runnable(dir) || analysisFolder?.path == dir.path ? tr(.processing) : tr(.waiting))
    } else {
      if let detail = dir.child("error.txt").value {
        m.row(tr(.errorDetails), "exclamationmark.triangle") {
          self.alert(tr(.processingError), UI.message(detail))
        }
      }
      m.row(tr(.retry), "arrow.clockwise") {
        self.lastFailure = nil
        do { try self.store.retry(dir) } catch {
          self.alert(tr(.processingError), error.localizedDescription)
        }
      }
    }
    m.row(tr(.showFiles), "folder") { NSWorkspace.shared.open(dir) }
    if !busy {
      m.row(tr(.trash), "trash") {
        guard self.alert(tr(.trashTitle), dir.title + tr(.trashDetail), [tr(.trash), tr(.cancel)]),
          !self.store.busy(dir), self.analysisFolder?.path != dir.path
        else { return }
        do {
          try self.store.updateLatest(removing: dir) {
            try fm.trashItem(at: dir, resultingItemURL: nil)
          }
        } catch {
          self.alert(tr(.trashFailed), error.localizedDescription)
        }
      }
    }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    indicatorItem = nil
    progressItem = nil
    warningItem = nil
    if recorder == nil { menu.section("Recap") }
    if transitioning {
      menu.row(tr(.wait))
    } else {
      let recording = recorder != nil
      let it = menu.row(
        recording ? tr(.stop) : tr(.start),
        recording ? "stop.circle.fill" : "record.circle"
      ) {
        // A stop item left open during an external stop must never start a new session.
        if recording { self.stop() } else if self.recorder == nil { self.toggle() }
      }
      if recording {
        it.attributedTitle = NSAttributedString(
          string: tr(.stop),
          attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
          ])
      }
      it.image = it.image?.withSymbolConfiguration(
        .init(paletteColors: recording ? [.white, .systemRed] : [.systemRed]))
      it.image?.isTemplate = false
      if hasShortcut {
        it.keyEquivalent = "r"
        it.keyEquivalentModifierMask = [.command, .option, .shift]
      } else {
        menu.row(tr(.keyBusy))
      }
      if recording {
        indicatorItem = menu.row(tr(.bothSources))
        warningItem = menu.row(tr(.checkSources), "exclamationmark.triangle")
        warningItem?.isHidden = warning == nil
      } else {
        menu.row(tr(.reminder))
      }
    }
    models.add(to: menu)
    let waiting = store.pending.filter { !store.runnable($0) }.count
    if waiting > 0 {
      menu.row(tr(.waitingCount, waiting))
    }
    if let dir = store.current {
      menu.divider()
      progressItem = menu.row(tr(.transcribing), "waveform") { NSWorkspace.shared.open(dir) }
      if !store.pending.isEmpty { menu.row(tr(.queued, store.pending.count)) }
    }
    if let message = lastFailure {
      menu.row(tr(.showError), "exclamationmark.triangle") {
        self.alert("Recap", UI.message(message))
        self.lastFailure = nil
        self.refresh()
      }
    }
    let history = store.all.filter { $0 != recorder?.folder }
    if let last = history.first(where: { $0.transcript.exists }) {
      menu.divider()
      menu.section(tr(.completed) + last.title)
      actions(menu, last)
      store.ready = false
    }
    menu.divider()
    let list = NSMenu()
    for dir in history {
      let group = NSMenu()
      actions(group, dir)
      let icon =
        dir.transcript.exists
        ? "doc.text" : (dir.child("error.txt").exists ? "exclamationmark.triangle" : "clock")
      list.row(dir.title, icon).submenu = group
    }
    if history.isEmpty { list.row(tr(.empty)) }
    list.divider()
    list.row(tr(.allFiles), "folder") { NSWorkspace.shared.open(self.store.calls) }
    menu.row(tr(.history), "clock.arrow.circlepath").submenu = list
    let languageMenu = NSMenu()
    for choice in LanguageChoice.allCases {
      let option = languageMenu.row(choice.name) {
        do {
          try UI.apply(choice)
          // The menu is reconstructed on every open. Refresh the status item now.
          self.refresh()
        } catch { self.alert(tr(.preferenceError), error.localizedDescription) }
      }
      option.state = UI.choice == choice ? .on : .off
    }
    menu.row(tr(.language), "globe").submenu = languageMenu
    let echo = menu.row(tr(.echoToggle)) {
      do { try self.store.setEchoSuppression(!self.store.echoSuppression) } catch {
        self.alert(tr(.echoError), error.localizedDescription)
      }
    }
    echo.state = store.echoSuppression ? .on : .off
    echo.toolTip = tr(.echoHint)
    menu.row(tr(.analysisMenu), "sparkles").submenu = analysisMenu()
    let help = NSMenu()
    help.row(tr(.mic), "mic") { self.settings("Microphone") }
    help.row(tr(.systemAudio), "speaker.wave.2") { self.settings("ScreenCapture") }
    help.divider()
    help.row(tr(.about), "questionmark.circle") {
      self.alert(
        tr(.version, appVersion, appBuild),
        tr(.help)
      )
    }
    help.row(tr(.version, appVersion, appBuild))
    menu.row(tr(.privacy), "gearshape").submenu = help
    menu.row(tr(.quit), "power") { NSApp.terminate(nil) }
    refresh()
  }
}
