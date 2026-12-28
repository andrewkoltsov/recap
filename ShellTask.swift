import Foundation

// Runs the user's command apart from Recap. A plain child process would share Recap's
// microphone and screen recording permissions. This one answers for itself.
final class ShellTask {
  let pid: pid_t
  private let lock = NSLock()
  private var running = true
  private var stopping = false

  private static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
    // RTLD_DEFAULT. The function has no public header, although browsers use it too.
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
  }
  // Only what a login shell needs. ZDOTDIR and similar would let someone else's files run.
  static var environment: [String: String] {
    let names = ["HOME", "USER", "LOGNAME", "PATH", "SHELL", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE"]
    return ProcessInfo.processInfo.environment.filter { names.contains($0.key) }
  }
  static func responsible(for pid: pid_t) -> pid_t? {
    typealias Get = @convention(c) (pid_t) -> pid_t
    return symbol("responsibility_get_pid_responsible_for_pid", Get.self)?(pid)
  }

  init(
    _ command: String, in folder: URL, input: URL, output: URL, log: URL, transcript: URL,
    done: @escaping (Int32) -> Void
  ) throws {
    func check(_ code: Int32) throws {
      if code != 0 { throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EINVAL) }
    }
    var attributes: posix_spawnattr_t?
    var files: posix_spawn_file_actions_t?
    try check(posix_spawnattr_init(&attributes))
    defer { posix_spawnattr_destroy(&attributes) }
    try check(posix_spawn_file_actions_init(&files))
    defer { posix_spawn_file_actions_destroy(&files) }
    typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
    guard let disclaim = Self.symbol("responsibility_spawnattrs_setdisclaim", Disclaim.self)
    else { throw POSIXError(.ENOTSUP) }
    try check(disclaim(&attributes, 1))
    // Its own process group, so that quitting Recap also ends what the shell started.
    try check(
      posix_spawnattr_setflags(
        &attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)))
    try check(posix_spawnattr_setpgroup(&attributes, 0))
    try check(posix_spawn_file_actions_addopen(&files, 0, input.path, O_RDONLY, 0))
    try check(posix_spawn_file_actions_addopen(&files, 1, output.path, O_WRONLY, 0))
    try check(posix_spawn_file_actions_addopen(&files, 2, log.path, O_WRONLY, 0))
    try check(posix_spawn_file_actions_addchdir_np(&files, folder.path))

    var values = Self.environment
    values["RECAP_TRANSCRIPT"] = transcript.path
    let words: [String] = ["/bin/zsh", "-lc", command]
    let pairs: [String] = values.map { "\($0.key)=\($0.value)" }
    let arguments: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) } + [nil]
    let environment: [UnsafeMutablePointer<CChar>?] = pairs.map { strdup($0) } + [nil]
    defer { for p in arguments + environment { free(p) } }
    var child: pid_t = 0
    try check(posix_spawn(&child, "/bin/zsh", &files, &attributes, arguments, environment))
    pid = child
    DispatchQueue.global(qos: .utility).async { [self] in
      var status: Int32 = 0
      // Wait without reaping first, so that terminate() never signals a reused number.
      var info = siginfo_t()
      var waited: Int32
      repeat { waited = waitid(P_PID, id_t(child), &info, WEXITED | WNOWAIT) }
      while waited != 0 && errno == EINTR
      let code: Int32 = lock.withLock {
        running = false
        guard waited == 0 else { return 1 }
        // During cancellation, the unreaped leader still reserves the process
        // group ID. Signal its remaining members before that ID can be reused.
        if stopping { kill(-child, SIGKILL) }
        var reaped: pid_t
        repeat { reaped = waitpid(child, &status, 0) } while reaped < 0 && errno == EINTR
        guard reaped == child else { return 1 }
        if stopping { return 128 + SIGTERM }
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
      }
      done(code)
    }
  }
  func terminate() {
    let requested = lock.withLock {
      guard running, !stopping else { return false }
      stopping = true
      kill(-pid, SIGTERM)
      return true
    }
    guard requested else { return }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { [self] in
      lock.withLock {
        if running { kill(-pid, SIGKILL) }
      }
    }
  }
}
