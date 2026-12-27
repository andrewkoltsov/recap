import Foundation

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
  let calls: URL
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
      $0.child("date.txt").exists && $0.child("mic.wav").exists && $0.child("system.wav").exists
    }.sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  func prepare() throws {
    try fm.createDirectory(
      at: calls, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
  func recover() {
    for dir in all.reversed() 
    where dir.child(".again").exists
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
    guard current != dir, !pending.contains(dir) else { return }
    let copy = dir.unused("transcript · " + (dir.transcriptModel ?? "old"))
    try fm.copyItem(at: dir.transcript, to: copy)
    try Data().write(to: dir.child(".again"))
    enqueue(dir)
  }
  // Only the marked line is meant for people. The rest is a log of the native library.
  static func problem(_ log: String) -> String {
    let mark = "recap-error: "
    let line = log.split(separator: "\n").last { $0.hasPrefix(mark) }
    return line.map { String($0.dropFirst(mark.count)) } ?? tr(.transcriptionFailed)
  }
  func enqueue(_ dir: URL) {
    guard current != dir, !pending.contains(dir) else { return }
    pending.append(dir)
    runNext()
  }
  func runNext() {
    guard current == nil, !pending.isEmpty, let model else {
      changed?()
      return
    }
    let dir = pending.removeFirst()
    current = dir
    ready = false
    try? fm.removeItem(at: dir.child("error.txt"))
    let p = Process()
    p.executableURL = core
    p.arguments = [dir.path, model.path]
    var environment = ProcessInfo.processInfo.environment
    environment["RECAP_LANGUAGE"] = UI.current.rawValue
    environment["RECAP_DATE"] = dir.title
    environment["RECAP_SPEAKERS"] = speakers?.path
    p.environment = environment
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
      var message: String?
      if p.terminationStatus != 0 || !dir.transcript.exists {
        let log = String(decoding: data.suffix(65536), as: UTF8.self)
        message = Self.problem(log)
        let end = "\nexit \(p.terminationStatus), reason \(p.terminationReason.rawValue)\n"
        try? (log + end).write(to: dir.child("worker.log"), atomically: true, encoding: .utf8)
      } else {
        try? fm.removeItem(at: dir.child("worker.log"))
      }
      DispatchQueue.main.async { self.complete(dir, message) }
    }
  }
  private func complete(_ dir: URL, _ message: String?) {
    current = nil
    task = nil
    try? fm.removeItem(at: dir.child(".again"))
    if let message {
      try? message.write(to: dir.child("error.txt"), atomically: true, encoding: .utf8)
      error?(message)
    } else {
      ready = true
    }
    runNext()
  }
}
