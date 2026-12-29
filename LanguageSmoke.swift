import AppKit
import ScreenCaptureKit

// Compiled only into Recap-smoke.app. Uses a disposable profile. No SCStream starts.
#if SMOKE
extension Recap {
  @MainActor func stopSmoke() async {
    precondition(smoke && store.model == nil)
    for code in [0, -3817, -3821] {
      let dir = try! store.newCall()
      var stopCalls = 0
      let r = try! Recorder(folder: dir, stopBackend: { stopCalls += 1 })
      observe(r)
      menuNeedsUpdate(menu)
      menu.update()
      precondition(indicator.face?.warning == false && menu.items[0].title == tr(.stop))
      if code == 0 {
        menu.performActionForItem(at: 0)
      } else {
        let event = NSError(
          domain: SCStreamError.errorDomain, code: code,
          userInfo: [NSLocalizedDescriptionKey: "Simulated capture event"])
        r.backendDidStop(event)
        r.backendDidStop(event)
      }
      for _ in 0..<1000 where recorder != nil { try! await Task.sleep(nanoseconds: 10_000_000) }
      precondition(recorder == nil && !transitioning && store.pending == [dir])
      precondition(stopCalls == (code == 0 ? 1 : 0))
      precondition(!indicator.pulsing && indicator.superview == nil && timer == nil)
      menuNeedsUpdate(menu)
      precondition((lastFailure != nil) == (code == -3821))
      precondition((menu.item(withTitle: tr(.showError)) != nil) == (code == -3821))
      if code == -3821 { precondition(status.button?.toolTip == "Simulated capture event") }
      precondition(!dir.child("error.txt").exists)
      print(
        "OK · stop", code, "· queued once ·", stopCalls, "backend requests · error",
        lastFailure != nil)
      store.pending.removeAll()
      lastFailure = nil
      try! fm.removeItem(at: dir)
      refresh()
    }
  }

  func runSmoke() {
    precondition(smoke)
    guard let dir = try? store.newCall() else { exit(2) }
    for name in ["mic.wav", "system.wav", "transcript.md"] {
      try! Data("mock-canary".utf8).write(to: dir.child(name))
    }
    refresh()
    menuNeedsUpdate(menu)
    menu.update()
    languageSmoke(dir)
    librarySmoke()
    analysisSmoke(dir)
    menuNeedsUpdate(menu)
    menu.update()
    let file = store.calls.child("проверка + & #").transcript
    guard let url = Bridge.draft(file),
      let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
      parts.scheme == "codex", parts.host == "threads", parts.path == "/new",
      parts.queryItems == [URLQueryItem(name: "prompt", value: Bridge.prompt(file))],
      menu.items.contains(where: { $0.title.contains(tr(.start)) && $0.isEnabled }),
      menu.item(withTitle: tr(.history))?.isEnabled == true,
      menu.item(withTitle: tr(.analyze))?.isEnabled == true,
      menu.item(withTitle: tr(.copy))?.isEnabled == true,
      store.all.first == dir, !Bridge.prompt(dir.transcript).contains("mock-canary"),
      menu.items.contains(where: {
        $0.title.hasPrefix(tr(.models))
          && $0.submenu?.items.filter { $0.title.contains(tr(.getQ8)) }.count == 2
      }), fm.isExecutableFile(atPath: store.core.path)
    else {
      for item in menu.items { print(item.title, item.isEnabled) }
      print("dir", store.all.first?.path ?? "nil", dir.path, store.all.first == dir)
      print(
        "core", store.core.path, fm.isExecutableFile(atPath: store.core.path), "app",
        Bridge.app != nil)
      print(Bridge.draft(file)?.absoluteString ?? "nil")
      exit(1)
    }
    print(
      "OK · AppKit · menu · Codex draft · \(Bridge.app?.path ?? "Codex not installed") · Rust"
    )
    print("OK · ⇧⌥⌘R menu binding (simulated, no registration)")
    if CommandLine.arguments.count >= 3 {
      let source = URL(fileURLWithPath: CommandLine.arguments[2])
      try! models.vault.prepare()
      try! models.vault.install(source, as: .ultra)
      if CommandLine.arguments.count == 4 {
        try! models.vault.install(URL(fileURLWithPath: CommandLine.arguments[3]), as: .v3)
      }
      let input = URL(fileURLWithPath: CommandLine.arguments[1])
      let target = try! store.newCall()
      for name in ["mic.wav", "system.wav"] {
        try! fm.copyItem(at: input.child(name), to: target.child(name))
      }
      store.changed = {
        guard self.store.current == nil && self.store.pending.isEmpty else { return }
        guard self.store.ready, let text = target.transcript.value,
          text.contains("pull request"), text.contains("integration tests"),
          self.store.calls.deletingLastPathComponent().child("latest.md").value == text
        else {
          print(self.lastFailure ?? "Processing test failed")
          exit(3)
        }
        print("OK · recovery · Swift → Rust → latest.md")
        print(text)
        self.store.changed = nil
        if CommandLine.arguments.count == 4 {
          self.models.choose(.v3)
          precondition(self.store.model?.lastPathComponent == SpeechModel.v3.filename)
          self.models.choose(.ultra)
          precondition(self.store.model?.lastPathComponent == SpeechModel.ultra.filename)
          print("OK · selection v3 → Ultra")
        }
        try? fm.removeItem(at: self.store.calls.deletingLastPathComponent())
        self.quitSmoke()
      }
      store.recover()
      precondition(store.model == nil && store.pending.count == 1)
      models.prepare()
      return
    }
    try? fm.removeItem(at: store.calls.deletingLastPathComponent())
    quitSmoke()
    return
  }

  func analysisSmoke(_ dir: URL) {
    precondition(analysis.target == .codex)
    for target in AnalysisTarget.allCases {
      try! analysis.select(target)
      precondition(analysis.target == target)
      let m = NSMenu()
      actions(m, dir)
      precondition(m.items[0].title == target.action && m.items[0].toolTip == target.hint)
      precondition(analysisMenu().items.filter { $0.state == .on }.map(\.title) == [target.action])
    }
    try! analysis.select(.codex)
    let link = URLComponents(url: Analysis.claude(dir.transcript)!, resolvingAgainstBaseURL: false)!
    precondition(link.scheme == "claude-cli" && link.host == "open")
    precondition(link.queryItems![0].value == Bridge.prompt(dir.transcript))
    precondition(!link.string!.contains("mock-canary"))
    let inline = try! Analysis.inline(dir.transcript)
    let tag = inline.split(separator: "\n").last!.dropFirst(2).dropLast()
    precondition(inline.contains("mock-canary") && tag.hasPrefix("transcript-"))
    precondition(inline.components(separatedBy: "<\(tag)>").count == 3)
    precondition(try! !Analysis.inline(dir.transcript).contains(tag))
    print("OK · analysis targets")
  }

  // Real child processes: success twice, a failure and an empty answer.
  @MainActor func commandSmoke() async {
    let dir = try! store.newCall()
    try! Data("mock-canary".utf8).write(to: dir.transcript)
    for (command, name) in [
      ("cat; echo noise >&2", "analysis.md"), ("cat \"$RECAP_TRANSCRIPT\"", "analysis 2.md"),
      ("echo broken >&2; exit 3", nil), ("true", nil),
    ] as [(String, String?)] {
      var result: Result<URL, Error>?
      _ = try! Analysis.run(command, on: dir.transcript) { result = $0 }
      let limit = Date() + 15
      while result == nil && Date() < limit { try! await Task.sleep(nanoseconds: 20_000_000) }
      switch result {
      case .success(let url):
        precondition(url.lastPathComponent == name && url.value!.contains("mock-canary"))
        precondition(!url.value!.contains("noise"))
      case .failure(let error):
        precondition(name == nil, error.localizedDescription)
        if command.contains("exit 3") {
          precondition(error.localizedDescription.contains("broken"))
        }
      case nil: preconditionFailure("timeout")
      }
    }
    let left = try! fm.contentsOfDirectory(atPath: dir.path)
    precondition(!left.contains { $0.hasPrefix(".analysis") })
    // The command answers for its own permissions and gets a clean environment. Quitting
    // Recap ends it together with its children.
    setenv("ZDOTDIR", "/nonexistent", 1)
    var stopped: Result<URL, Error>?
    let task = try! Analysis.run("echo \"[$ZDOTDIR]\" >&2; sleep 30; true", on: dir.transcript) {
      stopped = $0
    }
    unsetenv("ZDOTDIR")
    precondition(ShellTask.responsible(for: task.pid) == task.pid, "permissions are inherited")
    // Stop it only after the shell has started and written its line.
    let scratch = Analysis.scratch(root: store.root)
    let started = {
      (try? fm.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil))?.contains {
        $0.child("log").value?.contains("]") == true
      } == true
    }
    for _ in 0..<500 where !started() { try! await Task.sleep(nanoseconds: 20_000_000) }
    task.terminate()
    for _ in 0..<500 where stopped == nil { try! await Task.sleep(nanoseconds: 20_000_000) }
    guard case .failure(let error)? = stopped else { preconditionFailure("not stopped") }
    precondition(error.localizedDescription.contains("[]"), error.localizedDescription)
    task.terminate()
    try! fm.removeItem(at: dir)
    print("OK · analysis command")
  }

  func librarySmoke() {
    precondition(Library.problem("ggml noise\nrecap-error: No speech\nggml free") == "No speech")
    precondition(Library.problem("ggml_metal: noise") == tr(.transcriptionFailed))
    precondition(appVersion.split(separator: ".").count == 3)
    precondition(Disk.free(store.calls) ?? 0 > 0)
    let dir = try! store.newCall()
    for name in ["mic.wav", "system.wav"] { try! Data().write(to: dir.child(name)) }
    let text = "# Conversation\n\nDuration 00:00:01 · Parakeet Ultra · on device\n\nHi\n"
    try! text.write(to: dir.transcript, atomically: true, encoding: .utf8)
    precondition(dir.transcriptModel == SpeechModel.ultra.name)
    func rows() -> [String] {
      let m = NSMenu()
      actions(m, dir)
      return m.items.map(\.title)
    }
    let again = tr(.transcribeWith, SpeechModel.v3.name)
    precondition(!rows().contains { $0.hasPrefix(tr(.transcribeWith, "")) })
    models.active = .ultra
    precondition(rows().contains(tr(.transcribeWith, SpeechModel.ultra.name)))
    models.active = .v3
    precondition(rows().contains(again) && rows().contains(tr(.trash)))
    analysisFolder = dir
    precondition(!rows().contains(again) && !rows().contains(tr(.trash)))
    analysisFolder = nil
    // Fake model files exist only in this disposable smoke profile. Never start a worker with them.
    try! models.vault.prepare()
    for spec in SpeechModel.catalog + [.speakers] {
      try! Data().write(to: models.vault.path(spec))
    }
    models.installed = SpeechModel.catalog + [.speakers]
    models.active = .v3
    store.model = models.vault.path(.v3)
    store.speakers = models.vault.path(.speakers)
    store.shuttingDown = true
    try! store.redo(dir) // shutdown blocks new redos entirely
    precondition(store.pending.isEmpty && !dir.child(".again").exists)
    store.shuttingDown = false
    store.current = store.calls.child("busy-mock")
    try! store.redo(dir)
    precondition(store.pending == [dir] && dir.child(".again").exists)
    precondition(dir.child("transcript · Parakeet Ultra.md").value == text)
    let marker = try! Data(contentsOf: dir.child(".again"))
    let pinned = try! JSONDecoder().decode(Library.Selection.self, from: marker)
    precondition(pinned == .init(model: SpeechModel.v3.slug, speakers: true))
    precondition(!rows().contains(again) && !rows().contains(tr(.trash)))
    store.model = models.vault.path(.ultra)
    store.speakers = nil
    store.runNext()
    precondition(try! Data(contentsOf: dir.child(".again")) == marker)
    let recovered = Library(root: store.root)
    recovered.recover()
    precondition(recovered.pending == [dir] && !recovered.runnable(dir))
    recovered.verifiedModels = [.ultra]
    recovered.model = models.vault.path(.ultra)
    precondition(!recovered.runnable(dir))
    recovered.verifiedModels = [.v3, .speakers]
    precondition(recovered.runnable(dir))
    try! Data().write(to: dir.child(".again")) // legacy marker
    precondition(!recovered.runnable(dir))
    recovered.verifiedModels.append(.ultra)
    precondition(recovered.runnable(dir))
    store.current = nil
    store.pending.removeAll()
    models.active = nil
    store.model = nil
    store.speakers = nil
    models.installed = []
    for spec in SpeechModel.catalog + [.speakers] { try! fm.removeItem(at: models.vault.path(spec)) }
    // Repair latest without using the user's Trash or files.
    let retry = try! store.newCall()
    for name in ["mic.wav", "system.wav", "error.txt"] { try! Data().write(to: retry.child(name)) }
    let waiting = Library(root: store.root)
    waiting.current = store.calls.child("busy-mock")
    try! waiting.retry(retry)
    precondition(!retry.child("error.txt").exists && waiting.pending.contains(retry))
    let restarted = Library(root: store.root)
    restarted.recover()
    precondition(restarted.pending.contains(retry))
    try! fm.removeItem(at: retry)
    let previous = store.all.first(where: { $0 != dir && $0.transcript.exists })!
    let latest = store.root.child("latest.md")
    try! fm.createSymbolicLink(atPath: latest.path, withDestinationPath: "Calls/" + dir.lastPathComponent + "/transcript.md")
    try! store.updateLatest(removing: dir) { try fm.removeItem(at: dir) }
    precondition(try! fm.destinationOfSymbolicLink(atPath: latest.path) == "Calls/" + previous.lastPathComponent + "/transcript.md")
    try! fm.removeItem(at: latest)
    print("OK · pinned model and speaker recovery · latest repair · analysis exclusion · shutdown")
    func speakerRow() -> NSMenuItem? {
      let m = NSMenu()
      models.add(to: m)
      return m.items[0].submenu!.items.first {
        $0.title == tr(.speakersToggle) || $0.title.hasPrefix(tr(.speakersGet))
      }
    }
    try! models.vault.prepare()
    precondition(!models.separates && speakerRow()!.title.hasPrefix(tr(.speakersGet)))
    models.installed = [.speakers]
    models.separate(true)
    precondition(store.speakers == models.vault.path(.speakers) && speakerRow()!.state == .on)
    models.separate(false)
    precondition(store.speakers == nil && !models.separates && speakerRow()!.state == .off)
    precondition(models.active == nil && store.model == nil)
    models.installed = []
    print("OK · errors · version", appVersion, "· transcribe again · disk")
  }

  func languageSmoke(_ dir: URL) {
    precondition(smoke && UI.choice == .system)
    let root = store.calls.deletingLastPathComponent()
    precondition(!store.echoSuppression && !root.child("echo-suppression").exists)
    let system = LanguageChoice.system
    precondition(system.resolve(["ru-RU"]) == .ru)
    precondition(system.resolve(["RU_UA"]) == .ru)
    precondition(system.resolve(["en-GB"]) == .en)
    precondition(system.resolve(["pl-PL", "ru"]) == .en)
    precondition(system.resolve([]) == .en)
    let oldDate = dir.child("date.txt").value
    let mock = root.child("simulation")
    try! fm.createDirectory(at: mock, withIntermediateDirectories: true)
    let audio = try! Recorder(folder: mock, startTime: ProcessInfo.processInfo.systemUptime - 3756)
    precondition(
      RecordingFace.duration(3599) == "59:59" && RecordingFace.duration(3600) == "1:00:00")
    precondition(indicator.superview == nil && timer == nil)
    let short = RecordingFace(timer: "00:00", warning: false)
    let long = RecordingFace(timer: "12:00:00", warning: true)
    precondition(short.width < long.width && long.size.height <= NSStatusBar.system.thickness)
    func pick(_ t: String, _ w: Bool, _ room: CGFloat?, _ now: RecordingFace.Style? = nil)
      -> RecordingFace.Style
    { RecordingFace.fitting(t, warning: w, room: room, current: now).style }
    // 121 pt with the compact icon turned into 73 pt with the timer, in a real menu bar.
    precondition(pick("00:05", false, nil) == .full && pick("00:05", false, 159) == .full)
    precondition(pick("00:05", false, 121) == .compact && pick("00:05", false, 73) == .compact)
    precondition(pick("00:05", false, 121, .full) == .full && pick("00:05", false, 73, .full) == .compact)
    precondition(pick("1:00:00", true, 73) == .compact && pick("00:05", false, -30) == .compact)
    for warning in [false, true] {
      let compact = RecordingFace(timer: "1:00:00", warning: warning, style: .compact)
      precondition(compact.width == RecordingFace.icon(nil, "").size.width)
    }
    for time in ["00:05", "59:59", "1:00:00", "12:00:00"] {
      for warning in [false, true] {
        for room in stride(from: CGFloat(54), through: 200, by: 1) {
          let face = RecordingFace.fitting(time, warning: warning, room: room, current: nil)
          precondition(face.width + RecordingFace.padding <= room, "\(time) \(room)")
          // A chosen face is stable while the room is unchanged.
          precondition(pick(time, warning, room, face.style) == face.style)
        }
      }
    }
    flickerSmoke()
    for option in [LanguageChoice.ru, .en, .system] {
      menuNeedsUpdate(menu)
      menu.update()
      let submenu = menu.item(withTitle: tr(.language))!.submenu!
      precondition(submenu.items.count == 3)
      recorder = audio
      submenu.performActionForItem(at: LanguageChoice.allCases.firstIndex(of: option)!)
      precondition(recorder === audio && UI.choice == option)
      UI.load(root)
      precondition(UI.choice == option)
      menuNeedsUpdate(menu)
      menu.update()
      let ru = UI.current == .ru
      let first = menu.items[0]
      precondition(first.title == tr(.stop) && first.isEnabled && first.action != nil)
      precondition(
        first.keyEquivalent.lowercased() == "r"
          && first.keyEquivalentModifierMask == [.command, .option, .shift])
      precondition(first.attributedTitle?.string == tr(.stop))
      let button = status.button!
      precondition(
        button.toolTip?.contains(tr(.stopHint)) == true && button.toolTip?.contains("⇧⌥⌘R") == true)
      precondition(button.accessibilityLabel()?.contains(tr(.recordingHint)) == true)
      precondition(button.accessibilityHelp()?.contains(tr(.stopHint)) == true)
      precondition(warningItem?.isHidden == false && warning != nil)
      precondition(indicator.superview === button && indicator.face?.warning == true)
      precondition(status.length == indicator.face!.width && timer != nil)
      precondition(indicator.hitTest(.zero) == nil)
      button.layoutSubtreeIfNeeded()
      print(
        "Indicator · requested", status.length, "button", button.bounds.size, "content",
        indicator.frame.size)
      precondition(indicator.frame == button.bounds)
      indicator.setMotion(reduced: false)
      precondition(indicator.pulsing)
      indicator.setMotion(reduced: true)
      precondition(!indicator.pulsing && indicator.face != nil)
      indicator.show(short, on: status, button: button)
      precondition(status.length == short.width && indicator.face!.warning == false)
      for style in RecordingFace.Style.allCases {
        let face = RecordingFace(timer: "00:00", warning: true, style: style)
        indicator.show(face, on: status, button: button)
        button.layoutSubtreeIfNeeded()
        precondition(status.length == face.width && indicator.frame == button.bounds)
      }
      precondition(indicatorItem?.title.hasPrefix("1:02:") == true)
      refresh()
      precondition(status.length == indicator.face!.width && indicator.face!.warning)
      precondition(menu.item(withTitle: ru ? "Остановить запись" : "Stop Recording") != nil)
      precondition(status.button?.toolTip?.contains(ru ? "Идёт запись" : "Recording") == true)
      recorder = nil
      store.current = mock
      refresh()
      precondition(indicator.superview == nil && !indicator.pulsing && indicator.face == nil)
      precondition(status.length == NSStatusItem.variableLength && button.title.contains("%"))
      store.current = nil
      refresh()
      precondition(timer == nil && button.toolTip == tr(.idle))
      precondition(status.length == RecordingFace.glyph && button.image?.isTemplate == true)
      store.ready = true
      refresh()
      precondition(status.length == RecordingFace.glyph && button.image?.isTemplate == false)
      store.ready = false
      refresh()
      menuNeedsUpdate(menu)
      menu.update()
      for name in ru
        ? ["Язык", "История", "Начать запись", "Разобрать в Codex", "Доступ и справка"]
        : ["Language", "History", "Start Recording", "Analyze in Codex", "Permissions & Help"]
      {
        precondition(menu.item(withTitle: name)?.isEnabled == true, name)
      }
      // build.sh derives the build number from the version: 1.2.3 is 10203.
      let numbers = appVersion.split(separator: ".").compactMap { Int($0) }
      precondition(numbers.count == 3)
      precondition(appBuild == String(numbers[0] * 10000 + numbers[1] * 100 + numbers[2]))
      let versionTitle =
        ru
        ? "Recap · Версия \(appVersion) (сборка \(appBuild))"
        : "Recap · Version \(appVersion) (build \(appBuild))"
      let helpMenu = menu.item(withTitle: tr(.privacy))!.submenu!
      precondition(helpMenu.item(withTitle: tr(.about))?.action != nil)
      let versionItem = helpMenu.item(withTitle: versionTitle)
      precondition(versionItem != nil && versionItem?.action == nil, versionTitle)
      let echoTitle = ru ? "Подавление эха" : "Echo suppression"
      precondition(menu.item(withTitle: echoTitle)?.state == .off)
      let echoHint =
        ru
        ? "Фильтр может убрать похожую фразу с другим смыслом. Удалённые фразы сохранены в echo.md."
        : "The filter may remove a similar phrase with a different meaning. Removed phrases are saved in echo.md."
      precondition(menu.item(withTitle: echoTitle)?.toolTip == echoHint)
      for on in [true, false] {
        menu.performActionForItem(at: menu.indexOfItem(withTitle: echoTitle))
        menuNeedsUpdate(menu)
        menu.update()
        precondition(menu.item(withTitle: echoTitle)?.state == (on ? .on : .off))
        // A new instance reads the choice from disk, as after a restart.
        let reopened = Library(root: root)
        precondition(reopened.echoSuppression == on)
        precondition(
          reopened.workerEnvironment(dir, speakers: nil)["RECAP_ECHO"] == (on ? "1" : "0"))
      }
      let modelsMenu = menu.items.first { $0.title.hasPrefix(ru ? "Модели" : "Models") }!.submenu!
      precondition(
        modelsMenu.items.filter { $0.title.contains(ru ? "Скачать Q8_0" : "Download Q8_0") }.count
          == 2)
      precondition(SpeechModel.ultra.amount.contains(ru ? "МиБ" : "MiB"))
      precondition(tr(.downloading, 35) == (ru ? "Загрузка · 35%" : "Downloading · 35%"))
      precondition(tr(.http, 403).contains("403"))
      precondition(UI.message("No audio data. Check Recap permissions.") == tr(.audioEmpty))
      precondition(UI.message("Загрузка отменена.") == tr(.cancelled))
      precondition(tr(.wrongHash).contains(ru ? "отклонён" : "rejected"))
      let draft = Bridge.prompt(dir.transcript)
      precondition(draft.contains(dir.transcript.path) && draft.contains("#tN"))
      precondition(draft.contains(ru ? "на русском" : "in English"))
      precondition(draft.contains(ru ? "Игнорируй" : "Ignore"))
      precondition(draft.contains(ru ? "внешних системах" : "external systems"))
      precondition(dir.transcript.value == "mock-canary" && dir.child("date.txt").value == oldDate)
      for key in Phrase.allCases {
        let pair = key.values
        precondition(pair.en.filter { $0 == "\n" }.count == pair.ru.filter { $0 == "\n" }.count)
        precondition(!pair.en.contains("[.") && !pair.ru.contains("[."))
        precondition(!pair.ru.isEmpty && !pair.en.isEmpty)
        precondition(pair.en.range(of: "[А-Яа-яЁё]", options: .regularExpression) == nil)
        for n in 0...2 { precondition(pair.ru.contains("{\(n)}") == pair.en.contains("{\(n)}")) }
      }
      print("OK · UI", option.rawValue, "→", UI.current.rawValue, dir.title)
    }
    for track in audio.tracks { try! track.finish() }
  }

  // A model of the menu bar seen on a real Mac: the capture indicator is on our left
  // while both fit, else on our right. Our own width therefore changes our room.
  func flickerSmoke() {
    let bar = NSStatusBar.system.statusItem(withLength: RecordingFace.glyph)
    bar.isVisible = false
    defer { NSStatusBar.system.removeStatusItem(bar) }
    var timers = 0
    for gap in [CGFloat(0), 8, 20, 28] {
      for space in stride(from: CGFloat(90), through: 300, by: 1) {
        for warns in [false, true] {
          let view = RecordingIndicator(frame: .zero)
          var width = RecordingFace.glyph + RecordingFace.padding
          var changes: [Int] = []
          var shown = true
          for tick in 0..<120 {
            let capture = tick >= 2
            let left = !capture || width + RecordingFace.system + gap <= space
            let room = left ? space : space - RecordingFace.system
            shown = width + (capture ? gap : 0) <= room
            // The source warning comes and goes every 10 s.
            let next = view.choose(
              "00:05", warning: warns && tick / 20 % 2 == 1, room: room, visible: shown,
              now: 100 + Double(tick) / 2)
            if let old = view.face, old.style != next.style { changes.append(tick) }
            view.show(next, on: bar, button: bar.button!)
            width = next.width + RecordingFace.padding
          }
          precondition(
            changes.count <= 2 && !changes.contains { $0 > 50 }, "flicker \(space) \(changes)")
          precondition(shown || space < 48 + 38 + gap, "hidden \(space) \(gap)")
          if view.face?.style == .full { timers += 1 }
          view.hide(from: bar)
        }
      }
    }
    precondition(timers > 0)
    print("OK · no flicker beside the capture indicator")
  }
}
#endif
