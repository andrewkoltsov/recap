import AppKit

// State and menus live on the main queue. Imported files are never used in place.
final class ModelMenu {
  let vault: ModelVault
  let store: Library
  var update: (() -> Void)?
  var confirm: ((SpeechModel) -> Bool)?
  var installed: [SpeechModel] = [] {
    didSet { store.verifiedModels = installed }
  }
  var active: SpeechModel?
  private var problem: String?
  private var failed: SpeechModel?
  private var job: URLSessionDownloadTask?
  private var progressItem: NSMenuItem?
  private var summary: NSMenuItem?
  private var percent: Int?
  private var busy: String?
  private var downloading: SpeechModel?
  var status: String? {
    if let n = percent { return n < 100 ? tr(.downloading, n) : tr(.verifying) }
    return busy.map(UI.message)
  }
  var badge: String? {
    if let n = percent, n < 100 { return " \(n)%" }
    return status == nil ? nil : " …"
  }
  var failure: String? { problem.map(UI.message) }
  init(root: URL, store: Library, cache: URL?) {
    self.store = store
    vault = ModelVault(folder: root.child("Models"), cache: cache)
  }
  // Separating voices can be switched off without deleting the model.
  private var speakersFile: URL { vault.folder.child("speakers") }
  var separates: Bool { installed.contains(.speakers) && speakersFile.value != "off" }
  func separate(_ on: Bool) {
    do {
      try (on ? "on" : "off").write(to: speakersFile, atomically: true, encoding: .utf8)
    } catch { problem = error.localizedDescription }
    store.speakers = separates ? vault.path(.speakers) : nil
    publish()
    store.runNext()
  }
  func prepare() {
    busy = tr(.checking)
    publish()
    let vault = self.vault
    DispatchQueue.global(qos: .utility).async {
      var ok: [SpeechModel] = []
      var issue: String?
      do {
        try vault.prepare()
        for model in SpeechModel.catalog + [.speakers] {
          do {
            if vault.path(model).exists {
              try vault.verify(vault.path(model), model)
              ok.append(model)
            } else if model == .ultra, let local = vault.localSource(model) {
              try vault.install(local, as: model)
              ok.append(model)
            }
          } catch { issue = model.name + " · " + error.localizedDescription }
        }
      } catch { issue = error.localizedDescription }
      let valid = ok
      let message = issue
      DispatchQueue.main.async {
        self.installed = valid
        self.store.modelsChecked = true
        self.busy = nil
        self.problem = message
        self.store.speakers = self.separates ? vault.path(.speakers) : nil
        if let m = vault.preferred(valid.filter(SpeechModel.catalog.contains)) { self.choose(m) } else { self.publish(); self.store.runNext() }
      }
    }
  }
  func choose(_ m: SpeechModel) {
    guard installed.contains(m) else { return }
    guard vault.path(m).exists else {
      installed.removeAll { $0 == m }
      if active == m {
        active = nil
        store.model = nil
      }
      problem = tr(.missing)
      publish()
      store.runNext()
      return
    }
    do { try vault.select(m) } catch { problem = error.localizedDescription }
    active = m
    store.model = vault.path(m)
    publish()
    store.runNext()
  }
  func publish() {
    progressItem?.title = status ?? failure ?? tr(.done)
    summary?.title = label
    update?()
  }
  var label: String {
    if let status { return tr(.modelsPrefix) + status }
    if problem != nil { return tr(.modelIssue) }
    return tr(.modelsPrefix) + (active?.name ?? tr(.selectModel))
  }
  private func acquire(_ m: SpeechModel, local: URL?) {
    guard status == nil, !installed.contains(m) else { return }
    if local == nil && confirm?(m) != true { return }
    guard status == nil else { return }
    failed = nil
    problem = nil
    downloading = m
    let vault = self.vault
    if let local {
      busy = tr(.importing)
      publish()
      DispatchQueue.global(qos: .utility).async {
        do {
          try vault.prepare()
          try vault.install(local, as: m)
          DispatchQueue.main.async { self.complete(m, nil) }
        } catch { DispatchQueue.main.async { self.complete(m, error.localizedDescription) } }
      }
    } else {
      do { try vault.prepare() } catch {
        complete(m, error.localizedDescription)
        return
      }
      percent = 0
      publish()
      job = ModelDownload(
        m, vault,
        progress: { [weak self] value in
          DispatchQueue.main.async {
            guard let self, self.downloading == m else { return }
            self.percent = value
            self.publish()
          }
        },
        done: { [weak self] message in
          DispatchQueue.main.async { self?.complete(m, message) }
        }
      ).start()
    }
  }
  private func complete(_ m: SpeechModel, _ message: String?) {
    busy = nil
    percent = nil
    job = nil
    downloading = nil
    problem = message
    if message != nil {
      failed = m
      publish()
      return
    }
    installed.append(m)
    if m == .speakers { separate(true) } else { choose(m) }
  }
  func add(to menu: NSMenu) {
    let sub = NSMenu()
    progressItem = nil
    if let status {
      if let m = downloading { sub.section(m.name + " · " + m.amount) }
      progressItem = sub.row(status)
      if let job, percent != 100 {
        sub.row(tr(.cancelDownload), "xmark.circle") { if self.percent != 100 { job.cancel() } }
      }
      sub.divider()
    }
    if let problem = failure {
      sub.row(tr(.details), "exclamationmark.triangle") {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = tr(.install)
        a.informativeText = problem
        a.runModal()
      }.toolTip = problem
    }
    for m in SpeechModel.catalog {
      sub.section(m.name + (m == .ultra ? tr(.recommended) : ""))
      if installed.contains(m) {
        let item = sub.row("Q8_0 · " + m.amount + tr(.onMac), "internaldrive") { self.choose(m) }
        item.state = active == m ? .on : .off
      } else if status == nil {
        if let existing = vault.localSource(m) {
          sub.row(tr(.importModel) + m.amount, "square.and.arrow.down") {
            self.acquire(m, local: existing)
          }
        }
        sub.row(
          (failed == m ? tr(.retryDownload) : tr(.getQ8)) + " · " + m.amount,
          "arrow.down.circle"
        ) { self.acquire(m, local: nil) }
      } else {
        sub.row("Q8_0 · " + m.amount)
      }
    }
    sub.section(tr(.speakersTitle))
    if installed.contains(.speakers) {
      let item = sub.row(tr(.speakersToggle), "person.2.wave.2") { self.separate(!self.separates) }
      item.state = separates ? .on : .off
      item.toolTip = tr(.speakersHint)
    } else if status == nil {
      sub.row(tr(.speakersGet) + " · " + SpeechModel.speakers.amount, "arrow.down.circle") {
        self.acquire(.speakers, local: self.vault.localSource(.speakers))
      }.toolTip = tr(.speakersHint)
    }
    sub.divider()
    sub.row(tr(.modelFolder), "folder") { NSWorkspace.shared.open(self.vault.folder) }
    sub.row(tr(.credits), "doc.text") {
      NSWorkspace.shared.open(Bundle.main.resourceURL!.child("Notices.txt"))
    }
    summary = menu.row(label, "cpu")
    summary?.submenu = sub
  }
}
