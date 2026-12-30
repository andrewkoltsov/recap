import AppKit

// Application state and lifecycle. Recording, the status icon and the menu are in
// RecordingControl.swift, StatusIcon.swift and MainMenu.swift.
final class Recap: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let store: Library
  let models: ModelMenu
  let analysis: AnalysisSettings
  var analysisTask: ShellTask?
  var analysisFolder: URL?
  let menu = NSMenu()
  var status: NSStatusItem!
  var shortcut: Hotkey?
  var recorder: Recorder?
  var transitioning = false
  var warning: String?
  var endedDuringStart = false
  let indicator = RecordingIndicator(frame: .zero)
  var warningItem: NSMenuItem?
  var hasShortcut: Bool { smoke || shortcut?.enabled == true }
  var lastFailure: String?
  var indicatorItem: NSMenuItem?
  var progressItem: NSMenuItem?
  var timer: Timer?
  var activity: NSObjectProtocol?
  var confirming = false
  private var shutdownReply: (() -> Void)?
  var shuttingDown: Bool { store.shuttingDown }
  var lastToggle = Date.distantPast
  var diskCheckedAt = Date.distantPast
  var diskLow = false
  let smoke: Bool
  init(root: URL, smoke: Bool) {
    store = Library(root: root)
    analysis = AnalysisSettings(root: root)
    models = ModelMenu(
      root: root, store: store,
      cache: smoke ? nil : fm.homeDirectoryForCurrentUser.child(".cache/huggingface/hub"))
    self.smoke = smoke
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    if !smoke,
      NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!)
        .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })
    {
      NSApp.terminate(nil)
      return
    }
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    // AppKit persists visibility by autosave name, even for an unnamed item.
    // 0.3 smoke runs could leave the implicit Item-0 hidden across launches.
    status.autosaveName = smoke ? "RecapSmokeOnly" : "RecapMenu"
    status.isVisible = !smoke
    menu.delegate = self
    status.menu = menu
    status.button?.imagePosition = .imageLeading
    status.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    store.changed = { [weak self] in self?.refresh() }
    store.error = { [weak self] message in self?.lastFailure = message }
    models.update = { [weak self] in self?.refresh() }
    models.confirm = { [weak self] m in
      guard let self, !self.smoke else { return false }
      self.confirming = true
      defer { self.confirming = false }
      return self.alert(
        tr(.downloadTitle) + m.name + "?",
        "Q8_0 · " + m.amount + " · Hugging Face\n" + m.repository
          + tr(.downloadDetails)
          + (m == .ultra ? ", Moondream" : "")
          + tr(m == .speakers ? .speakersCredit : .downloadCredit),
        [tr(.download), tr(.cancel)])
    }
    #if SMOKE
      precondition(status.autosaveName == "RecapSmokeOnly" && !status.isVisible)
      Task { @MainActor in
        await self.stopSmoke()
        await self.commandSmoke()
        await self.shutdownSmoke()
        self.runSmoke()
      }
      return
    #else
    shortcut = Hotkey { [weak self] in self?.toggle() }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
    do {
      try store.prepare()
      Analysis.cleanAbandoned(root: store.calls.deletingLastPathComponent())
      models.prepare()
      store.recover()
    } catch { lastFailure = error.localizedDescription }
    refresh()
    if !UserDefaults.standard.bool(forKey: "intro") {
      confirming = true
      _ = alert(
        tr(.introTitle),
        tr(.intro),
        [tr(.gotIt)])
      UserDefaults.standard.set(true, forKey: "intro")
      confirming = false
    }
    #endif
  }

  // Finder / Launch Services reopen is also useful if a notch or a long
  // application menu obscures the item. Never toggle recording here.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    guard !smoke, !confirming, !shuttingDown, let status else { return false }
    status.isVisible = true
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.confirming, !self.shuttingDown, let screen = NSScreen.main else { return }
      let area = screen.visibleFrame
      let x = self.status.button?.window?.frame.midX ?? area.maxX
      let edge = screen.auxiliaryTopRightArea?.minX ?? area.minX
      let origin = NSPoint(
        x: x > edge && x < area.maxX ? x : area.maxX - 40,
        y: min(area.maxY, screen.frame.maxY - NSStatusBar.system.thickness) - 2)
      self.menu.popUp(positioning: nil, at: origin, in: nil)
    }
    return false
  }

  @discardableResult func alert(_ title: String, _ text: String, _ buttons: [String] = [tr(.ok)])
    -> Bool
  {
    if smoke { return false }
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = title
    a.informativeText = text
    for b in buttons { a.addButton(withTitle: b) }
    return a.runModal() == .alertFirstButtonReturn
  }
  func settings(_ pane: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane)
    {
      NSWorkspace.shared.open(url)
    }
  }
  func need(_ pane: String, _ text: String) {
    if alert(
      tr(.permission),
      text
        + tr(.permissionDetail),
      [tr(.openSettings), tr(.cancel)])
    {
      settings(pane)
    }
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if shuttingDown { return .terminateLater }
    if confirming { return .terminateCancel }
    // While a start is still waiting for permissions there is no recorder and nothing to lose.
    if recorder == nil && store.task == nil && store.current == nil && analysisTask == nil {
      return .terminateNow
    }
    if recorder != nil {
      confirming = true
      let confirmed = alert(tr(.quitTitle), tr(.resume), [tr(.stopQuit), tr(.cancel)])
      confirming = false
      guard confirmed else { return .terminateCancel }
    }
    // Answering "later" instead of "cancel" lets a restart or logout of the Mac continue.
    beginShutdown { sender.reply(toApplicationShouldTerminate: true) }
    return .terminateLater
  }

  func beginShutdown(reply: @escaping () -> Void) {
    guard !shuttingDown else { return }
    shutdownReply = reply
    store.onShutdownReady = { [weak self] in self?.checkShutdown() }
    store.shuttingDown = true
    if let worker = store.task, worker.isRunning { worker.terminate() }
    analysisTask?.terminate()
    if recorder != nil && !transitioning { stop() }
    // Reply after applicationShouldTerminate has returned, even if already idle.
    DispatchQueue.main.async { self.checkShutdown() }
  }

  func checkShutdown() {
    // A start without a recorder cannot create one any more: toggle checks shuttingDown first.
    // So an unanswered permission request does not hold up the quit.
    guard shuttingDown, recorder == nil, store.task == nil,
      store.current == nil, analysisTask == nil, let reply = shutdownReply
    else { return }
    shutdownReply = nil
    DispatchQueue.main.async { reply() }
  }
}
