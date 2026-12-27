import CryptoKit
import Foundation

struct SpeechModel: Equatable {
  let name: String, slug: String, revision: String, digest: String
  let size: Int64
  var filename: String { slug + "-Q8_0.gguf" }
  var repository: String { "handy-computer/" + slug + "-gguf" }
  var source: URL {
    URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(filename)")!
  }
  var amount: String { String(format: tr(.size), Double(size) / 1_048_576) }
  static let ultra = SpeechModel(
    name: "Parakeet Ultra", slug: "parakeet-ultra",
    revision: "a1539be1b849ea7463b88343e5277b373d0c4ea9",
    digest: "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59", size: 740_363_168)
  static let v3 = SpeechModel(
    name: "Parakeet TDT 0.6B v3", slug: "parakeet-tdt-0.6b-v3",
    revision: "d8d8c32cb2017c57e5307767343e97870f8a7f53",
    digest: "5859f77944efcd8eafa23a6350731960b2b55b2203df51f319665c807d802cc7", size: 739_508_576)
  static let catalog = [ultra, v3]
  // Not a transcription model. It tells voices apart and is always optional.
  static let speakers = SpeechModel(
    name: "Sortformer 4spk v2.1", slug: "diar_streaming_sortformer_4spk-v2.1",
    revision: "60ebab3ef7cae9869be0abcde13360347e96ba03",
    digest: "a5dacdc650790266c7a362e54e6bf51952015487edaa606c4e11632bc32442a9", size: 139_310_336)
}
enum ModelError: LocalizedError {
  case reason(String)
  var errorDescription: String? {
    switch self {
    case .reason(let message): return message
    }
  }
}

// A model is published only by renaming a verified, independent file inside Models.
struct ModelVault {
  let folder: URL
  let cache: URL?
  private let files = FileManager.default
  func path(_ m: SpeechModel) -> URL { folder.appendingPathComponent(m.filename) }
  var preference: URL { folder.appendingPathComponent("selected") }
  func preferred(_ installed: [SpeechModel]) -> SpeechModel? {
    let saved = try? String(contentsOf: preference, encoding: .utf8)
    return installed.first(where: { $0.filename == saved }) ?? installed.first
  }
  func select(_ m: SpeechModel) throws {
    try m.filename.write(to: preference, atomically: true, encoding: .utf8)
  }
  func prepare() throws {
    try files.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    for url in try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    where url.lastPathComponent.hasPrefix(".recap-") && url.pathExtension == "partial" {
      try? files.removeItem(at: url)
    }
  }
  func localSource(_ m: SpeechModel) -> URL? {
    guard let cache else { return nil }
    let repo = cache.appendingPathComponent("models--handy-computer--\(m.slug)-gguf")
    // The blob name is its expected SHA-256. Never write into a third-party cache.
    let blob = repo.appendingPathComponent("blobs/" + m.digest)
    if files.fileExists(atPath: blob.path) { return blob }
    let snapshots = repo.appendingPathComponent("snapshots")
    for rev in (try? files.contentsOfDirectory(at: snapshots, includingPropertiesForKeys: nil))
      ?? []
    {
      let item = rev.appendingPathComponent(m.filename).resolvingSymlinksInPath()
      if item.path.hasPrefix(repo.resolvingSymlinksInPath().path + "/")
        && files.fileExists(atPath: item.path)
      {
        return item
      }
    }
    return nil
  }
  func verify(_ url: URL, _ model: SpeechModel) throws {
    let attrs = try files.attributesOfItem(atPath: url.path)
    guard attrs[.type] as? FileAttributeType == .typeRegular,
      (attrs[.size] as? NSNumber)?.int64Value == model.size
    else {
      throw ModelError.reason(tr(.wrongSize))
    }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    while let block = try file.read(upToCount: 1024 * 1024), !block.isEmpty {
      hash.update(data: block)
    }
    let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
    guard digest == model.digest else {
      throw ModelError.reason(tr(.wrongHash))
    }
  }
  func install(_ input: URL, as model: SpeechModel, move: Bool = false) throws {
    let tmp = folder.appendingPathComponent(".recap-\(UUID().uuidString).partial")
    defer { try? files.removeItem(at: tmp) }
    if move {
      try files.moveItem(at: input, to: tmp)
    } else {
      try files.copyItem(at: input, to: tmp)
    }
    guard try files.attributesOfItem(atPath: tmp.path)[.type] as? FileAttributeType == .typeRegular
    else {
      throw ModelError.reason(tr(.wrongFile))
    }
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmp.path)
    try verify(tmp, model)
    let f = try FileHandle(forWritingTo: tmp)
    try f.synchronize()
    try f.close()
    if rename(tmp.path, path(model).path) != 0 {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}

// URLSession calls delegates on its serial background queue. Keep callback file
// handling and checksum verification here, never on AppKit's main queue.
final class ModelDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  let vault: ModelVault, model: SpeechModel
  let progress: (Int) -> Void
  let done: (String?) -> Void
  private var outcome: String? = tr(.incomplete)
  private var finished = false
  private var last = -1
  init(
    _ model: SpeechModel, _ vault: ModelVault, progress: @escaping (Int) -> Void,
    done: @escaping (String?) -> Void
  ) {
    self.model = model
    self.vault = vault
    self.progress = progress
    self.done = done
  }
  func start() -> URLSessionDownloadTask {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForRequest = 60
    config.timeoutIntervalForResource = 7200
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    let task = session.downloadTask(with: model.source)
    task.resume()
    return task
  }
  static func allowed(_ u: URL?) -> Bool {
    guard let u, u.scheme == "https", let h = u.host?.lowercased(), u.user == nil, u.password == nil
    else { return false }
    return h == "huggingface.co" || h.hasSuffix(".huggingface.co") || h == "hf.co"
      || h.hasSuffix(".hf.co")
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(Self.allowed(request.url) ? request : nil)
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten n: Int64, totalBytesExpectedToWrite expected: Int64
  ) {
    if n > model.size {
      outcome = tr(.large)
      finished = true
      downloadTask.cancel()
      return
    }
    let value = Int(min(99, 100 * n / model.size))
    if last != value {
      last = value
      progress(value)
    }
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    finished = true
    guard let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200,
      Self.allowed(http.url)
    else {
      outcome =
        tr(.http, (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0)
      return
    }
    progress(100)
    do {
      try vault.install(location, as: model, move: true)
      outcome = nil
    } catch { outcome = error.localizedDescription }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    defer { session.finishTasksAndInvalidate() }
    if !finished, let error {
      outcome =
        (error as NSError).code == NSURLErrorCancelled
        ? tr(.cancelled) : tr(.network) + error.localizedDescription
    }
    done(outcome)
  }
}
