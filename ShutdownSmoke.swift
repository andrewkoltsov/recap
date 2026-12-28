import AppKit

#if SMOKE
extension Recap {
  @MainActor func shutdownSmoke() async {
    precondition(smoke && !shuttingDown && recorder == nil)
    let root = store.calls.deletingLastPathComponent()
    let scratch = Analysis.scratch(root: root)
    let abandoned = scratch.child(UUID().uuidString)
    try! fm.createDirectory(at: abandoned, withIntermediateDirectories: true)
    try! Data("stale".utf8).write(to: abandoned.child("input"))
    let unrelated = scratch.child("unrelated")
    try! Data().write(to: unrelated)
    Analysis.cleanAbandoned(root: root)
    precondition(!abandoned.exists && unrelated.exists)
    try! fm.removeItem(at: unrelated)

    let dir = try! store.newCall()
    defer { try! fm.removeItem(at: dir) }
    try! Data("synthetic".utf8).write(to: dir.transcript)
    var backendStops = 0
    observe(try! Recorder(folder: dir, stopBackend: { backendStops += 1 }))
    var completed = false
    var replied = false
    analysisTask = try! Analysis.run(
      "trap '' TERM; while :; do /bin/sleep 1; done",
      on: dir.transcript
    ) { [weak self] result in
      guard case .failure = result else { preconditionFailure("command succeeded during shutdown") }
      completed = true
      self?.analysisTask = nil
      self?.analysisFolder = nil
      self?.checkShutdown()
    }
    analysisFolder = dir
    let entries = try! fm.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil)
    precondition(entries.count == 1 && !entries[0].child("input").exists)
    try! await Task.sleep(nanoseconds: 300_000_000)
    beginShutdown {
      precondition(completed && self.recorder == nil && backendStops == 1)
      replied = true
    }
    precondition(!replied)
    let limit = Date() + 10
    while !replied && Date() < limit { try! await Task.sleep(nanoseconds: 20_000_000) }
    precondition(replied && analysisTask == nil && analysisFolder == nil)
    precondition((try! fm.contentsOfDirectory(atPath: scratch.path)).isEmpty)
    precondition(store.pending.contains(dir))
    store.pending.removeAll()
    store.shuttingDown = false
    store.onShutdownReady = nil
    refresh()
    print("OK · quit waits for recorder and cancellation-resistant command · scratch cleanup")
  }
  // Leaves through the real quit path of macOS, with a command that ignores SIGTERM.
  func quitSmoke() {
    let dir = try! store.newCall()
    try! Data("synthetic".utf8).write(to: dir.transcript)
    analysisTask = try! Analysis.run(
      "trap '' TERM; while :; do /bin/sleep 1; done", on: dir.transcript
    ) { [weak self] _ in
      self?.analysisTask = nil
      self?.checkShutdown()
    }
    let scratch = Analysis.scratch(root: store.root)
    let started = Date()
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: nil
    ) { _ in
      precondition(self.analysisTask == nil && Date().timeIntervalSince(started) > 0.8)
      precondition(try! fm.contentsOfDirectory(atPath: scratch.path).isEmpty)
      try! fm.removeItem(at: self.store.root)
      print("OK · real quit waits for the command and is not cancelled")
    }
    // Outside a main queue block, like the menu and the quit event of macOS.
    RunLoop.main.perform {
      NSApp.terminate(nil)
      preconditionFailure("quit was cancelled")
    }
  }
}
#endif
