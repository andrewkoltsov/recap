import Foundation
import Darwin

let fm = FileManager.default
extension URL {
  func child(_ name: String) -> URL { appendingPathComponent(name) }
  var exists: Bool { fm.fileExists(atPath: path) }
  var value: String? { try? String(contentsOf: self, encoding: .utf8) }
  var transcript: URL { child("transcript.md") }
  func unused(_ name: String) -> URL {
    var url = child(name + ".md")
    var n = 2
    while url.exists {
      url = child("\(name) \(n).md")
      n += 1
    }
    return url
  }
  // The worker writes the model name on the third line, before any speech.
  var transcriptModel: String? {
    guard let file = try? FileHandle(forReadingFrom: transcript) else { return nil }
    defer { try? file.close() }
    let head = String(decoding: (try? file.read(upToCount: 400)) ?? Data(), as: UTF8.self)
    let lines = head.split(separator: "\n", maxSplits: 2)
    guard lines.count > 1 else { return nil }
    return SpeechModel.catalog.map(\.name).first { lines[1].contains(" · " + $0 + " · ") }
  }
  var title: String {
    // Session IDs start with milliseconds since the epoch. Never rewrite a
    // legacy date or transcript just to display it in a different language.
    if lastPathComponent.count >= 14, lastPathComponent.dropFirst(13).first == "-",
      let ms = Int64(lastPathComponent.prefix(13))
    {
      return UI.date(Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    return child("date.txt").value ?? lastPathComponent
  }
}

enum Disk {
  // Two tracks take about 230 MB an hour.
  static let minimumToStart: Int64 = 500_000_000
  static let minimumToContinue: Int64 = 200_000_000
  static func free(_ folder: URL) -> Int64? {
    // A new URL, because resource values are cached.
    let values = try? URL(fileURLWithPath: folder.path).resourceValues(forKeys: [
      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
    ])
    if let n = values?.volumeAvailableCapacityForImportantUsage, n > 0 { return n }
    return values?.volumeAvailableCapacity.map(Int64.init)
  }
  static func text(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
}

final class Library {
  struct Selection: Codable, Equatable {
    let model: String
    let speakers: Bool
  }
  let calls: URL
  var verifiedModels: [SpeechModel] = []
  var modelsChecked = false
  var shuttingDown = false
  var onShutdownReady: (() -> Void)?
  var root: URL { calls.deletingLastPathComponent() }
  private func verifiedPath(_ spec: SpeechModel) -> URL? {
    let url = root.child("Models").child(spec.filename)
    guard verifiedModels.contains(spec), let attrs = try? fm.attributesOfItem(atPath: url.path),
      attrs[.type] as? FileAttributeType == .typeRegular else { return nil }
    return url
  }
  var selection: Selection? {
    guard let model, let spec = SpeechModel.catalog.first(where: { verifiedPath($0)?.path == model.path })
    else { return nil }
    return Selection(model: spec.slug, speakers: speakers != nil && speakers?.path == verifiedPath(.speakers)?.path)
  }
  private func selectionFile(_ dir: URL) -> URL {
    dir.child(dir.child(".again").exists ? ".again" : ".selection")
  }
  private func selectionFor(_ dir: URL) throws -> Selection? {
    let marker = selectionFile(dir)
    guard marker.exists else { return nil }
    let data = try Data(contentsOf: marker)
    if data.isEmpty && marker.lastPathComponent == ".again" { return nil }
    return try JSONDecoder().decode(Selection.self, from: data)
  }
  private func pin(_ dir: URL, _ selected: Selection) throws {
    try JSONEncoder().encode(selected).write(to: selectionFile(dir), options: .atomic)
  }
  func runnable(_ dir: URL) -> Bool {
    // Invalid metadata is handled as an error by runNext, never as a path.
    do {
      guard let selected = try selectionFor(dir) ?? selection else { return false }
      guard let spec = SpeechModel.catalog.first(where: { $0.slug == selected.model }) else { return true }
      return modelsChecked || (verifiedPath(spec) != nil && (!selected.speakers || verifiedPath(.speakers) != nil))
    } catch { return true }
  }
  func busy(_ dir: URL) -> Bool { current == dir || pending.contains(dir) }
  func updateLatest(removing dir: URL, _ remove: () throws -> Void) throws {
    let lock = open(root.child(".latest.lock").path, O_WRONLY | O_CREAT | O_NOFOLLOW, 0o600)
    guard lock >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(lock) }
    guard flock(lock, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    let link = root.child("latest.md")
    let old = try? fm.destinationOfSymbolicLink(atPath: link.path)
    // Only touch our symbolic link. Preserve an unrelated ordinary file.
    let target = "Calls/" + dir.lastPathComponent + "/transcript.md"
    let parts = old?.split(separator: "/", omittingEmptySubsequences: false)
    let ours = parts.map {
      $0.count == 3 && $0[0] == "Calls" && !$0[1].isEmpty && !$0[1].hasPrefix(".")
        && $0[2] == "transcript.md"
    } ?? false
    let needsRepair = ours && (old == target || !link.exists)
    try remove()
    guard needsRepair else { return }
    if let previous = all.first(where: { $0 != dir && $0.transcript.exists }) {
      let tmp = root.child(".latest-" + UUID().uuidString)
      defer { try? fm.removeItem(at: tmp) }
      try fm.createSymbolicLink(atPath: tmp.path, withDestinationPath: "Calls/" + previous.lastPathComponent + "/transcript.md")
      if rename(tmp.path, link.path) != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    } else { try fm.removeItem(at: link) }
  }
  let core = Bundle.main.bundleURL.child("Contents/MacOS/recap-core")
  var model: URL?
  var speakers: URL?
  var current: URL?
  var pending: [URL] = []
  var changed: (() -> Void)?
  var error: ((String) -> Void)?
  var ready = false
  var task: Process?
  init(root: URL) { calls = root.child("Calls") }
  var all: [URL] {
    let urls =
      (try? fm.contentsOfDirectory(
        at: calls, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    // Normalize file provider URLs (including /var -> /private/var) to the
    // same root used by newCall, so an active recording never enters history.
    return urls.map { calls.appendingPathComponent($0.lastPathComponent, isDirectory: true) }.filter
    {
      guard let attributes = try? fm.attributesOfItem(atPath: $0.path),
        attributes[.type] as? FileAttributeType == .typeDirectory else { return false }
      return $0.child("date.txt").exists && $0.child("mic.wav").exists && $0.child("system.wav").exists
    }.sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  func prepare() throws {
    try fm.createDirectory(
      at: calls, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
  func recover() {
    for dir in all.reversed() 
    where dir.child(".again").exists || dir.child(".selection").exists
      || (!dir.transcript.exists && !dir.child("error.txt").exists)
    {
      enqueue(dir)
    }
  }
  func newCall() throws -> URL {
    try prepare()
    let date = Date()
    let id =
      String(format: "%013lld", Int64(date.timeIntervalSince1970 * 1000)) + "-"
      + UUID().uuidString.prefix(6)
    let dir = calls.appendingPathComponent(id, isDirectory: true)
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    try UI.date(date).write(to: dir.child("date.txt"), atomically: true, encoding: .utf8)
    return dir
  }
  // Transcribe a finished recording with the selected model. The old text may have
  // been edited, so it stays beside the new one. The marker survives a restart.
  func redo(_ dir: URL) throws {
    guard !shuttingDown, !busy(dir), let selected = selection else { return }
    let copy = dir.unused("transcript · " + (dir.transcriptModel ?? "old"))
    try fm.copyItem(at: dir.transcript, to: copy)
    do {
      try JSONEncoder().encode(selected).write(to: dir.child(".again"), options: .atomic)
    } catch {
      try? fm.removeItem(at: copy)
      throw error
    }
    enqueue(dir)
  }
  // Only the marked line is meant for people. The rest is a log of the native library.
  static func problem(_ log: String) -> String {
    let mark = "recap-error: "
    let line = log.split(separator: "\n").last { $0.hasPrefix(mark) }
    return line.map { String($0.dropFirst(mark.count)) } ?? tr(.transcriptionFailed)
  }
  func retry(_ dir: URL) throws {
    guard !shuttingDown, !busy(dir) else { return }
    let problem = dir.child("error.txt")
    // Removing the previous failure makes the retry recoverable even before
    // a verified transcription model has been selected.
    if problem.exists { try fm.removeItem(at: problem) }
    enqueue(dir)
  }
  func enqueue(_ dir: URL) {
    guard !busy(dir) else { return }
    pending.append(dir)
    runNext()
  }
  // Off unless explicitly enabled. Read for every worker, so retries use the current choice.
  private var echoFile: URL { root.child("echo-suppression") }
  var echoSuppression: Bool { echoFile.value == "1" }
  func setEchoSuppression(_ on: Bool) throws {
    try (on ? "1" : "0").write(to: echoFile, atomically: true, encoding: .utf8)
  }
  func workerEnvironment(_ dir: URL, speakers: URL?) -> [String: String] {
    var environment = ProcessInfo.processInfo.environment
    environment["RECAP_LANGUAGE"] = UI.current.rawValue
    environment["RECAP_DATE"] = dir.title
    environment["RECAP_SPEAKERS"] = speakers?.path
    environment["RECAP_ECHO"] = echoSuppression ? "1" : "0"
    return environment
  }
  func runNext() {
    // Pin waiting work as soon as the first verified selection is available,
    // even if another worker has not finished yet.
    if let selected = selection {
      for dir in pending {
        do {
          if try selectionFor(dir) == nil { try pin(dir, selected) }
        } catch { self.error?(error.localizedDescription) }
      }
    }
    guard !shuttingDown, current == nil, let index = pending.firstIndex(where: runnable) else {
      changed?()
      return
    }
    let dir = pending.remove(at: index)
    current = dir
    ready = false
    let model: URL
    let speakerModel: URL?
    do {
      guard let selected = try selectionFor(dir) ?? selection,
        let spec = SpeechModel.catalog.first(where: { $0.slug == selected.model }),
        let path = verifiedPath(spec), !selected.speakers || verifiedPath(.speakers) != nil
      else { throw ModelError.reason(tr(.missing)) }
      try pin(dir, selected)
      model = path
      speakerModel = selected.speakers ? verifiedPath(.speakers) : nil
    } catch {
      complete(dir, error.localizedDescription)
      return
    }
    try? fm.removeItem(at: dir.child("error.txt"))
    let p = Process()
    p.executableURL = core
    p.arguments = [dir.path, model.path]
    p.environment = workerEnvironment(dir, speakers: speakerModel)
    p.qualityOfService = .utility
    let err = Pipe()
    p.standardError = err
    task = p
    changed?()
    // Drain concurrently. Native backends may write more than one pipe buffer.
    do { try p.run() } catch {
      complete(dir, error.localizedDescription)
      return
    }
    DispatchQueue.global(qos: .utility).async {
      let data = err.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      let log = String(decoding: data.suffix(65536), as: UTF8.self)
      DispatchQueue.main.async {
        var message: String?
        if !self.shuttingDown {
          if p.terminationStatus != 0 || !dir.transcript.exists {
            message = Self.problem(log)
            let end = "\nexit \(p.terminationStatus), reason \(p.terminationReason.rawValue)\n"
            try? (log + end).write(to: dir.child("worker.log"), atomically: true, encoding: .utf8)
          } else {
            try? fm.removeItem(at: dir.child("worker.log"))
          }
        }
        self.complete(dir, message)
      }
    }
  }
  private func complete(_ dir: URL, _ message: String?) {
    current = nil
    task = nil
    if shuttingDown {
      onShutdownReady?()
      return
    }
    try? fm.removeItem(at: dir.child(".again"))
    try? fm.removeItem(at: dir.child(".selection"))
    if let message {
      try? message.write(to: dir.child("error.txt"), atomically: true, encoding: .utf8)
      error?(message)
    } else {
      ready = true
    }
    runNext()
  }
}
