import CryptoKit
import Foundation

@main struct ModelTests {
  static func main() throws {
    let args = CommandLine.arguments
    let base = URL(fileURLWithPath: args[1])
    let clean = ModelVault(folder: base.appendingPathComponent("Models"), cache: nil)
    try clean.prepare()
    let ultra = SpeechModel.ultra
    let v3 = SpeechModel.v3
    if args.contains("--cancel") {
      try clean.verify(clean.path(v3), v3)
      let sem = DispatchSemaphore(value: 0)
      let first = DispatchSemaphore(value: 0)
      var message: String?
      let download = ModelDownload(
        v3, clean, progress: { _ in first.signal() },
        done: { error in
          message = error
          sem.signal()
        })
      let running = download.start()
      guard first.wait(timeout: .now() + 90) == .success else {
        running.cancel()
        exit(5)
      }
      running.cancel()
      guard sem.wait(timeout: .now() + 30) == .success, message == tr(.cancelled) else {
        exit(6)
      }
      try clean.verify(clean.path(v3), v3)
      print("OK · interrupted HTTPS · rollback")
      return
    }
    if args.contains("--download") {
      precondition(
        clean.localSource(v3) == nil && !FileManager.default.fileExists(atPath: clean.path(v3).path)
      )
      print("Clean profile ·", v3.source)
      let sem = DispatchSemaphore(value: 0)
      var failure: String?
      var advances = [Int]()
      let job = ModelDownload(
        v3, clean,
        progress: { i in
          advances.append(i)
          if i % 10 == 0 {
            print(i)
            fflush(stdout)
          }
        },
        done: { message in
          failure = message
          sem.signal()
        })
      let task = job.start()
      guard sem.wait(timeout: .now() + 2000) == .success else {
        task.cancel()
        exit(3)
      }
      if let failure {
        print(failure)
        exit(4)
      }
      try clean.verify(clean.path(v3), v3)
      precondition(advances.count > 2 && advances.last == 100)
      print("OK · HTTPS · progress · SHA-256 ·", clean.path(v3).path)
      return
    }
    if args.contains("--import") {
      let hub = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        ".cache/huggingface/hub")
      let withCache = ModelVault(folder: clean.folder, cache: hub)
      guard let source = withCache.localSource(ultra) else {
        throw ModelError.reason("Нет Ultra в кэше")
      }
      try withCache.install(source, as: ultra)
      try clean.verify(clean.path(ultra), ultra)
      let info = try FileManager.default.attributesOfItem(atPath: source.path)
      let copy = try FileManager.default.attributesOfItem(atPath: clean.path(ultra).path)
      precondition(info[.systemFileNumber] as? NSNumber != copy[.systemFileNumber] as? NSNumber)
      print("OK · separate Ultra ·", clean.path(ultra).path)
      return
    }
    let test = SpeechModel(
      name: "Test", slug: "fixture", revision: "0",
      digest: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", size: 3)
    let fixture = base.appendingPathComponent("test")
    try Data("abc".utf8).write(to: fixture)
    try clean.install(fixture, as: test)
    for wrong in ["ab", "abd", "abcd"] {
      try Data(wrong.utf8).write(to: fixture)
      do {
        try clean.install(fixture, as: test)
        fatalError("Invalid input accepted")
      } catch { print("Rejected", error.localizedDescription) }
      try clean.verify(clean.path(test), test)
    }
    let stale = clean.folder.appendingPathComponent(".recap-test.partial")
    try Data("ab".utf8).write(to: stale)
    try clean.prepare()
    precondition(!FileManager.default.fileExists(atPath: stale.path))
    precondition(!ModelDownload.allowed(URL(string: "http://huggingface.co")))
    precondition(!ModelDownload.allowed(URL(string: "https://huggingface.co.fake.test")))
    precondition(ModelDownload.allowed(URL(string: "https://us.aws.cdn.hf.co")))
    precondition(clean.preferred([]) == nil)
    try clean.select(v3)
    precondition(clean.preferred([ultra, v3]) == v3 && clean.preferred([ultra]) == ultra)
    try clean.select(ultra)
    try clean.verify(clean.path(test), test)
    print("OK · corruption · partial · rollback · redirect · selection")
  }
}
