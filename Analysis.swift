import AppKit

// Where a finished transcript goes. Every option starts with the user's click.
enum AnalysisTarget: String, CaseIterable {
  case codex, claude, chatgpt, command
  var action: String {
    switch self {
    case .codex: return tr(.analyze)
    case .claude: return tr(.analyzeClaude)
    case .chatgpt: return tr(.analyzeChatGPT)
    case .command: return tr(.analyzeCommand)
    }
  }
  var hint: String {
    switch self {
    case .codex: return tr(.draftHint)
    case .claude: return tr(.claudeHint)
    case .chatgpt: return tr(.chatgptHint)
    case .command: return tr(.commandHint)
    }
  }
}

// The choice and the command live beside the other settings, under Recap's own root.
struct AnalysisSettings {
  let root: URL
  private var choice: URL { root.child("analysis-target") }
  private var script: URL { root.child("analysis-command") }
  var target: AnalysisTarget { AnalysisTarget(rawValue: choice.value ?? "") ?? .codex }
  var command: String { script.value ?? "" }
  func select(_ target: AnalysisTarget) throws {
    try target.rawValue.write(to: choice, atomically: true, encoding: .utf8)
  }
  func save(command: String) throws {
    try command.write(to: script, atomically: true, encoding: .utf8)
  }
}

enum Analysis {
  // Documented at code.claude.com/docs/en/deep-links. The prompt is filled in, not sent.
  static func claude(_ file: URL) -> URL? {
    var c = URLComponents()
    c.scheme = "claude-cli"
    c.host = "open"
    c.queryItems = [
      URLQueryItem(name: "q", value: Bridge.prompt(file)),
      URLQueryItem(name: "cwd", value: file.deletingLastPathComponent().path),
    ]
    c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return c.url
  }
  static func inline(_ file: URL) throws -> String {
    let text = try String(contentsOf: file, encoding: .utf8)
    // A random tag, so that words in the conversation cannot close it.
    let tag = "transcript-" + UUID().uuidString.lowercased()
    return tr(.inlinePrompt, tag) + "\n\n<\(tag)>\n" + text + "\n</\(tag)>\n"
  }
  static func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
  // Runs the user's own command in their login shell. The prompt with the transcript
  // goes to standard input, the answer becomes analysis.md. Files instead of pipes
  // cannot block on a long answer.
  static func run(
    _ command: String, on file: URL, done: @escaping (Result<URL, Error>) -> Void
  ) throws -> Process {
    let dir = file.deletingLastPathComponent()
    let id = UUID().uuidString.prefix(6)
    let input = dir.child(".analysis-\(id).in")
    let output = dir.child(".analysis-\(id).out")
    let log = dir.child(".analysis-\(id).log")
    func clean() { for url in [input, output, log] { try? fm.removeItem(at: url) } }
    do {
      try inline(file).write(to: input, atomically: true, encoding: .utf8)
      for url in [output, log] { try Data().write(to: url) }
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/bin/zsh")
      p.arguments = ["-lc", command]
      p.currentDirectoryURL = dir
      var environment = ProcessInfo.processInfo.environment
      environment["RECAP_TRANSCRIPT"] = file.path
      p.environment = environment
      p.standardInput = try FileHandle(forReadingFrom: input)
      p.standardOutput = try FileHandle(forWritingTo: output)
      p.standardError = try FileHandle(forWritingTo: log)
      p.terminationHandler = { p in
        let result = Result<URL, Error> {
          let answer = output.value ?? ""
          guard p.terminationStatus == 0 else {
            throw Problem(
              tr(.commandFailed, p.terminationStatus) + "\n" + String((log.value ?? "").suffix(600)))
          }
          guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Problem(tr(.commandEmpty))
          }
          let saved = dir.unused("analysis")
          try fm.moveItem(at: output, to: saved)
          return saved
        }
        clean()
        DispatchQueue.main.async { done(result) }
      }
      try p.run()
      return p
    } catch {
      clean()
      throw error
    }
  }
}

extension Recap {
  func analyze(_ file: URL) {
    let target = analysis.target
    let failed: (String) -> Void = { [weak self] in self?.alert(tr(.analysisFailed), $0) }
    switch target {
    case .codex:
      Bridge.open(file) { [weak self] in self?.alert(tr(.codexError), $0) }
    case .claude:
      guard let url = Analysis.claude(file), NSWorkspace.shared.urlForApplication(toOpen: url) != nil
      else { return failed(tr(.missingClaude)) }
      NSWorkspace.shared.open(url)
    case .chatgpt:
      do { Analysis.copy(try Analysis.inline(file)) } catch {
        return failed(error.localizedDescription)
      }
      NSWorkspace.shared.open(URL(string: "https://chatgpt.com/")!)
    case .command:
      guard analysisTask == nil else { return }
      guard !analysis.command.isEmpty || editCommand() else { return }
      do {
        analysisTask = try Analysis.run(analysis.command, on: file) { [weak self] result in
          self?.analysisTask = nil
          switch result {
          case .success(let url): self?.openText(url)
          case .failure(let error): failed(error.localizedDescription)
          }
        }
      } catch { failed(error.localizedDescription) }
    }
  }
  func openText(_ file: URL) {
    NSWorkspace.shared.open(
      [file], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
      configuration: .init()
    ) { _, error in
      if error != nil {
        DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting([file]) }
      }
    }
  }
  @discardableResult func editCommand() -> Bool {
    if smoke { return false }
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = tr(.commandTitle)
    a.informativeText = tr(.commandDetail)
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
    field.stringValue = analysis.command
    field.placeholderString = "ollama run MODEL"
    a.accessoryView = field
    a.addButton(withTitle: tr(.save))
    a.addButton(withTitle: tr(.cancel))
    a.window.initialFirstResponder = field
    guard a.runModal() == .alertFirstButtonReturn else { return false }
    let command = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    do { try analysis.save(command: command) } catch {
      alert(tr(.preferenceError), error.localizedDescription)
      return false
    }
    return !command.isEmpty
  }
  func analysisMenu() -> NSMenu {
    let m = NSMenu()
    for target in AnalysisTarget.allCases {
      let item = m.row(target.action) {
        if target == .command, self.analysis.command.isEmpty, !self.editCommand() { return }
        do { try self.analysis.select(target) } catch {
          self.alert(tr(.preferenceError), error.localizedDescription)
        }
      }
      item.toolTip = target.hint
      item.state = analysis.target == target ? .on : .off
    }
    m.divider()
    m.row(tr(.editCommand), "terminal") { self.editCommand() }
    return m
  }
}
