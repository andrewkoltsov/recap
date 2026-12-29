import Foundation
import ScreenCaptureKit

@main struct StopTests {
  static func main() async throws {
    let domain = SCStreamError.errorDomain
    let cancel = NSError(domain: domain, code: -3817)
    let crash = NSError(domain: domain, code: -3821)
    let foreign = NSError(domain: "local.recap.test", code: -3817)
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    for (name, events, stopError, expected) in [
      ("external", [cancel, cancel], nil, nil),
      ("streamError", [crash, cancel], nil, crash),
      ("errorAfterCancel", [cancel, crash], nil, crash),
      ("foreignDomain", [foreign], nil, foreign),
      ("normal", [], nil, nil),
      ("failedStop", [], crash, crash),
      ("simultaneousStop", [], cancel, nil),
    ] as [(String, [NSError], NSError?, NSError?)] {
      let dir = root.appendingPathComponent(name)
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      var requests = 0
      var reports = 0
      let r = try Recorder(
        folder: dir,
        stopBackend: {
          requests += 1
          if let stopError { throw stopError }
        })
      if !events.isEmpty {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          r.onEnd = {
            reports += 1
            if reports == 1 { continuation.resume() }
          }
          for e in events { r.backendDidStop(e) }
        }
      }
      for _ in 0..<2 {
        do {
          try await r.stop()
          precondition(expected == nil)
        } catch { precondition((error as NSError) == expected) }
      }
      precondition(requests == (events.isEmpty ? 1 : 0))
      precondition(reports == (events.isEmpty ? 0 : 1))
      for file in ["mic.wav", "system.wav"] {
        let data = try Data(contentsOf: dir.appendingPathComponent(file))
        precondition(data.count == 44 && data.prefix(4) == Data("RIFF".utf8))
      }
      print("OK", name, "delegate notifications", reports, "stopCapture requests", requests)
    }
    try await microphone(root)
  }

  // Waits for a result instead of a fixed time: CI machines can be slow. The short pause
  // afterwards would show an attempt too many.
  static func settle(_ done: () -> Bool) async throws {
    let limit = Date() + 10
    while !done() && Date() < limit { try await Task.sleep(nanoseconds: 5_000_000) }
    try await Task.sleep(nanoseconds: 100_000_000)
  }

  // Simulates changes of the default input. No device is touched.
  static func microphone(_ root: URL) async throws {
    for (name, failures, expected, stuck) in [
      ("switch", 0, ["b"], false), ("retry", 2, ["b", "b", "b"], false),
      ("stuck", 9, ["b", "b", "b", "b"], true),
    ] {
      let dir = root.appendingPathComponent("mic-" + name)
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let lock = NSLock()
      var used: [String] = []
      let r = try Recorder(
        folder: dir, retryDelay: 0.01, microphone: "a",
        useMicrophone: { id in
          let n = lock.withLock {
            used.append(id)
            return used.count
          }
          if n <= failures { throw Problem("busy") }
        })
      r.follow("a")
      r.follow(nil)
      r.follow("b")
      r.follow("b")
      try await settle { lock.withLock { used.count >= expected.count } && r.microphoneStuck == stuck }
      precondition(lock.withLock { used } == expected, "\(name) \(used)")
      precondition(r.microphoneStuck == stuck)
      try await r.stop()
      r.follow("c")
      try await Task.sleep(nanoseconds: 50_000_000)
      precondition(lock.withLock { used } == expected)
      print("OK microphone", name, used)
    }
    // A route change during the fourth failed attempt's retry delay must
    // receive its own complete retry budget.
    for target in ["c", "a"] {
      let dir = root.appendingPathComponent("mic-changed-during-retry-" + target)
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let lock = NSLock()
      var used: [String] = []
      let r = try Recorder(
        folder: dir, retryDelay: 0.1, microphone: "a",
        useMicrophone: { id in
          let n = lock.withLock {
            used.append(id)
            return used.filter { $0 == id }.count
          }
          if id == "b" || n < 4 { throw Problem("busy") }
        })
      r.follow("b")
      let limit = Date() + 10
      while lock.withLock({ used.count < 4 }) && Date() < limit {
        try await Task.sleep(nanoseconds: 5_000_000)
      }
      precondition(lock.withLock { used.count == 4 })
      r.follow(target)
      let expected = Array(repeating: "b", count: 4) + Array(repeating: target, count: 4)
      try await settle { lock.withLock { used.count >= expected.count } && !r.microphoneStuck }
      precondition(lock.withLock { used } == expected)
      precondition(!r.microphoneStuck)
      try await r.stop()
      print("OK microphone changed during retry", used)
    }
    print("OK default input", Microphone.current == nil ? "none" : "found")
  }
}
