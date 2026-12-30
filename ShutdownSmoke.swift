import AppKit

#if SMOKE
extension Recap {
  private static let stubborn =
    "trap '' TERM; echo recap-trap-ready; while :; do /bin/sleep 1; done"

  private func poll(_ condition: () -> Bool) -> Bool {
    let limit = Date() + 10
    while !condition() {
      guard Date() < limit else { return false }
      usleep(20_000)
    }
    return true
  }
  // The command's output file shows that the shell has installed its trap.
  private func awaitTrap(_ task: ShellTask, in scratch: URL) {
    let ready = poll {
      let entries = (try? fm.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil)) ?? []
      return entries.contains {
        (try? String(contentsOf: $0.child("output"), encoding: .utf8))?
          .contains("recap-trap-ready") == true
      }
    }
    if !ready {
      // terminate() never signals a reused process group and escalates to SIGKILL itself.
      task.terminate()
      _ = groupGone(task.pid)
    }
    precondition(ready, "command did not install its TERM trap in time")
  }
  // Killed orphans may stay visible briefly until launchd reaps them.
  private func groupGone(_ pid: pid_t) -> Bool {
    poll { kill(-pid, 0) == -1 && errno == ESRCH }
  }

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

    // A start that waits for permissions has no recorder: quit without a question or a wait.
    // In smoke runs every question is answered with Cancel.
    transitioning = true
    precondition(applicationShouldTerminate(NSApp) == .terminateNow)
    var left = false
    beginShutdown { left = true }
    let leaveLimit = Date() + 10
    while !left && Date() < leaveLimit { try! await Task.sleep(nanoseconds: 20_000_000) }
    precondition(left, "a pending permission request held up the quit")
    transitioning = false
    store.shuttingDown = false
    store.onShutdownReady = nil

    let dir = try! store.newCall()
    defer { try! fm.removeItem(at: dir) }
    try! Data("synthetic".utf8).write(to: dir.transcript)
    var backendStops = 0
    observe(try! Recorder(folder: dir, stopBackend: { backendStops += 1 }))
    // An existing recording still needs a confirmation, also while it starts or stops.
    for busy in [true, false] {
      transitioning = busy
      precondition(applicationShouldTerminate(NSApp) == .terminateCancel)
      precondition(!shuttingDown && recorder != nil)
    }
    var completed = false
    var replied = false
    analysisTask = try! Analysis.run(
      Self.stubborn,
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
    let pid = analysisTask!.pid
    awaitTrap(analysisTask!, in: scratch)
    beginShutdown {
      precondition(completed && self.recorder == nil && backendStops == 1)
      replied = true
    }
    precondition(!replied)
    let limit = Date() + 10
    while !replied && Date() < limit { try! await Task.sleep(nanoseconds: 20_000_000) }
    precondition(replied && analysisTask == nil && analysisFolder == nil)
    precondition(groupGone(pid), "command processes survived shutdown")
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
      Self.stubborn, on: dir.transcript
    ) { [weak self] _ in
      self?.analysisTask = nil
      self?.checkShutdown()
    }
    let scratch = Analysis.scratch(root: store.root)
    let pid = analysisTask!.pid
    awaitTrap(analysisTask!, in: scratch)
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: nil
    ) { _ in
      precondition(self.analysisTask == nil)
      precondition(self.groupGone(pid), "command processes survived quit")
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
