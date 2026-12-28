import AVFoundation
import AppKit
import CoreAudio
import ScreenCaptureKit

struct Problem: LocalizedError {
  let errorDescription: String?
  init(_ text: String) { errorDescription = text }
}

// Each Track is confined to the SCStream output queue. Store PCM immediately.
// The Rust worker finalises the WAV header from file size, including after a crash.
final class Track {
  private let file: FileHandle
  private var converter: AVAudioConverter?
  private let format = AVAudioFormat(
    commonFormat: .pcmFormatInt16, sampleRate: 16_000,
    channels: 1, interleaved: true)!
  private var count = 0
  private var lastSync = 0
  private var offset: Double?
  var lastPacket = -Double.infinity, lastSignal = -Double.infinity
  init(_ url: URL) throws {
    try Data(count: 44).write(to: url, options: .withoutOverwriting)
    file = try FileHandle(forWritingTo: url)
    try file.seekToEnd()
  }

  func append(_ sample: CMSampleBuffer, elapsed: Double, hostStart: Double) throws {
    let frames = sample.numSamples
    guard frames > 0 else { return }
    guard let desc = sample.formatDescription else { throw Problem(tr(.noDescription)) }
    let source = AVAudioFormat(cmAudioFormatDescription: desc)
    guard let pcm = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(frames))
    else { throw Problem(tr(.unknownFormat)) }
    pcm.frameLength = AVAudioFrameCount(frames)
    let code = CMSampleBufferCopyPCMDataIntoAudioBufferList(
      sample, at: 0, frameCount: Int32(frames), into: pcm.mutableAudioBufferList)
    guard code == noErr else { throw Problem(tr(.readAudio, code)) }
    if converter?.inputFormat != source {
      converter = AVAudioConverter(from: source, to: format)
      converter?.primeMethod = .none
      converter?.downmix = true
    }
    let capacity = ceil(Double(frames) * 16000 / source.sampleRate) + 128
    guard let converter,
      let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity))
    else { throw Problem(tr(.resample)) }
    var sent = false
    var error: NSError?
    let status = converter.convert(to: out, error: &error) { _, flag in
      if sent {
        flag.pointee = .noDataNow
        return nil
      }
      sent = true
      flag.pointee = .haveData
      return pcm
    }
    if let error { throw error }
    guard status != .error, let data = out.int16ChannelData?[0] else {
      throw Problem(tr(.pcm))
    }
    let n = Int(out.frameLength)
    if n == 0 { return }
    // Prefer shared host timestamps. Map device-local clocks to arrival time
    // once, and re-anchor on discontinuities (e.g. Bluetooth route changes).
    let pts = sample.presentationTimeStamp.seconds
    let arrival = max(0, elapsed - Double(frames) / source.sampleRate)
    if pts.isFinite && (offset == nil || abs(pts - (offset ?? 0) - arrival) > 2) {
      offset = abs(pts - hostStart - arrival) < 0.6 ? hostStart : pts - arrival
    }
    let time = pts.isFinite ? pts - (offset ?? 0) : arrival
    let gap = max(0, Int((time * 16000).rounded())) - count
    if gap > 800 {
      try file.seek(toOffset: UInt64(44 + 2 * (count + gap)))
      count += gap
    }
    let skip = gap < -800 ? min(n, -gap) : 0
    guard count + n < 2_147_483_600 else {
      throw Problem(tr(.wavLimit))
    }
    try file.write(contentsOf: Data(bytes: data.advanced(by: skip), count: 2 * (n - skip)))
    count += n - skip
    lastPacket = elapsed
    if UnsafeBufferPointer(start: data, count: n).contains(where: { $0 > 65 || $0 < -65 }) {
      lastSignal = elapsed
    }
    if count - lastSync > 64000 {
      try file.synchronize()
      lastSync = count
    }
  }
  func finish() throws {
    // Make WAVs playable even while the user is still choosing a model.
    var header = Data("RIFF".utf8)
    func field<T: FixedWidthInteger>(_ x: T) {
      var v = x.littleEndian
      withUnsafeBytes(of: &v) { header.append(contentsOf: $0) }
    }
    field(UInt32(36 + count * 2))
    header.append(Data("WAVEfmt ".utf8))
    field(UInt32(16))
    field(UInt16(1))
    field(UInt16(1))
    field(UInt32(16000))
    field(UInt32(32000))
    field(UInt16(2))
    field(UInt16(16))
    header.append(Data("data".utf8))
    field(UInt32(count * 2))
    try file.seek(toOffset: 0)
    try file.write(contentsOf: header)
    try file.synchronize()
    try file.close()
  }
}

// The default input of macOS. The listener lives as long as the process.
enum Microphone {
  static let changed = Notification.Name("local.recap.microphone")
  private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress
  {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
  }
  static let watch: Void = {
    var a = address(kAudioHardwarePropertyDefaultInputDevice)
    AudioObjectAddPropertyListenerBlock(
      AudioObjectID(kAudioObjectSystemObject), &a, DispatchQueue.main
    ) { _, _ in NotificationCenter.default.post(name: changed, object: nil) }
  }()
  // The same string as AVCaptureDevice.uniqueID.
  static var current: String? {
    var device = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var a = address(kAudioHardwarePropertyDefaultInputDevice)
    guard
      AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &device) == noErr,
      device != kAudioObjectUnknown
    else { return nil }
    var uid: Unmanaged<CFString>?
    size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    a = address(kAudioDevicePropertyDeviceUID)
    guard AudioObjectGetPropertyData(device, &a, 0, nil, &size, &uid) == noErr else { return nil }
    return uid?.takeRetainedValue() as String?
  }
}

final class Recorder: NSObject, SCStreamDelegate, SCStreamOutput {
  let folder: URL
  let queue = DispatchQueue(label: "local.recap.audio", qos: .userInitiated)
  let tracks: [Track]
  // Lifecycle flags belong to the serial audio queue. Never wait for disk I/O
  // on the main thread just to paint the meter.
  private let meterLock = NSLock()
  private var meters = Array(
    repeating: (signal: -Double.infinity, packet: -Double.infinity), count: 2)
  private var stopBackend: (() async throws -> Void)?
  private var stopTask: Task<Void, Error>?
  // Microphone in use, the one macOS asks for, and the call that changes it.
  private var microphone: String?
  private var wanted: String?
  private var switching = false
  private var useMicrophone: ((String) async throws -> Void)?
  private let retryDelay: Double
  private var stuck = false
  var microphoneStuck: Bool { meterLock.withLock { stuck } }
  private var backendEnded = false
  private var failure: Error?
  private var ended = false
  private var reported = false
  private var startTime = 0.0
  var onEnd: (() -> Void)?
  var elapsed: Double { max(0, ProcessInfo.processInfo.systemUptime - startTime) }

  init(
    folder: URL, startTime: Double = ProcessInfo.processInfo.systemUptime,
    retryDelay: Double = 1, microphone: String? = nil,
    useMicrophone: ((String) async throws -> Void)? = nil,
    stopBackend: (() async throws -> Void)? = nil
  ) throws {
    self.retryDelay = retryDelay
    self.microphone = microphone
    self.useMicrophone = useMicrophone
    self.stopBackend = stopBackend
    self.startTime = startTime
    self.folder = folder
    tracks = try ["mic.wav", "system.wav"].map { try Track(folder.appendingPathComponent($0)) }
  }
  deinit { NotificationCenter.default.removeObserver(self) }
  private static func configuration(_ microphone: String?) -> SCStreamConfiguration {
    let config = SCStreamConfiguration()
    config.capturesAudio = true
    config.excludesCurrentProcessAudio = true
    config.sampleRate = 48000
    config.channelCount = 2
    config.captureMicrophone = true
    config.microphoneCaptureDeviceID = microphone
    config.width = 2
    config.height = 2
    config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
    config.showsCursor = false
    return config
  }
  func begin(_ display: SCDisplay) async throws {
    let filter = SCContentFilter(display: display, excludingWindows: [])
    let input = Microphone.current ?? AVCaptureDevice.default(for: .audio)?.uniqueID
    let capture = SCStream(
      filter: filter, configuration: Self.configuration(input), delegate: self)
    try capture.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
    try capture.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
    startTime = ProcessInfo.processInfo.systemUptime
    do {
      try await capture.startCapture()
      queue.sync {
        stopBackend = { try await capture.stopCapture() }
        microphone = input
        useMicrophone = { try await capture.updateConfiguration(Self.configuration($0)) }
      }
      _ = Microphone.watch
      // Bluetooth headphones change the route several times in a row.
      NotificationCenter.default.addObserver(
        self, selector: #selector(microphoneChanged(_:)), name: Microphone.changed, object: nil)
      // It may have changed while capture was starting.
      follow(Microphone.current)
    } catch {
      guard Self.userStopped(error) else { throw error }
      backendDidStop(error)
    }
  }
  @objc private func microphoneChanged(_ notification: Notification) {
    queue.asyncAfter(deadline: .now() + 0.7) { [weak self] in
      self?.follow(Microphone.current)
    }
  }
  func stream(
    _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard !ended, !reported, sample.isValid, sample.dataReadiness == .ready,
      type == .microphone || type == .audio
    else { return }
    do {
      let index = type == .microphone ? 0 : 1
      let track = tracks[index]
      try track.append(sample, elapsed: elapsed, hostStart: startTime)
      meterLock.withLock { meters[index] = (track.lastSignal, track.lastPacket) }
    } catch { report(error) }
  }
  // Move the recording to another microphone. The track re-anchors its clock itself.
  func follow(_ id: String?) {
    queue.async { [self] in
      guard let id, !ended, stopTask == nil else { return }
      wanted = id
      guard !switching, id != microphone || microphoneStuck else { return }
      switching = true
      Task { await applyMicrophone() }
    }
  }
  private func applyMicrophone() async {
    var failures = 0
    var attempted: String?
    var uncertain = microphoneStuck
    while true {
      let next: (id: String, use: (String) async throws -> Void)? = queue.sync {
        if wanted != attempted {
          attempted = wanted
          failures = 0
        }
        guard !ended, stopTask == nil, failures < 4, let wanted, let useMicrophone,
          wanted != microphone || uncertain
        else {
          switching = false
          meterLock.withLock { stuck = uncertain }
          return nil
        }
        return (wanted, useMicrophone)
      }
      guard let next else { return }
      do {
        try await next.use(next.id)
        queue.sync { microphone = next.id }
        failures = 0
        uncertain = false
      } catch {
        // A failed update might have changed part of the backend's state.
        // Confirm the route even if the next request returns to the last
        // successful device.
        uncertain = true
        failures += 1
        try? await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000))
      }
    }
  }
  static func userStopped(_ error: Error) -> Bool {
    let e = error as NSError
    return e.domain == SCStreamError.errorDomain
      && e.code == SCStreamError.Code.userStopped.rawValue
  }
  func stream(_ stream: SCStream, didStopWithError error: Error) {
    backendDidStop(error)
  }
  func backendDidStop(_ error: Error) {
    queue.async {
      self.backendEnded = true
      self.report(Self.userStopped(error) ? nil : error)
    }
  }
  private func report(_ error: Error?) {
    guard !ended else { return }
    if failure == nil { failure = error }
    guard !reported else { return }
    reported = true
    DispatchQueue.main.async { self.onEnd?() }
  }
  func indicators() -> [String] {
    let now = elapsed
    let snapshot = meterLock.withLock { meters }
    return snapshot.map { t in
      if now - t.signal < 2 { return tr(.signal) }
      if now > 6 && now - t.packet > 6 { return tr(.noData) }
      return tr(.silence)
    }
  }
  func stop() async throws {
    // All callers join one shutdown. The delegate notification already means
    // capture has stopped, even if it carries an actual stream error.
    let task: Task<Void, Error> = queue.sync {
      if let stopTask { return stopTask }
      let requestStop = backendEnded ? nil : stopBackend
      stopBackend = nil
      let task = Task<Void, Error> {
        do { try await requestStop?() } catch {
          if !Self.userStopped(error) {
            queue.sync { if failure == nil { failure = error } }
          }
        }
        try queue.sync {
          ended = true
          for track in tracks {
            do { try track.finish() } catch { if failure == nil { failure = error } }
          }
          if let failure { throw failure }
        }
      }
      stopTask = task
      return task
    }
    try await task.value
  }
}
