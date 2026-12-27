import AVFoundation
import ScreenCaptureKit

// Feed synthetic speech through the same CMSampleBuffer -> Track path as SCStream.
@main struct Simulation {
  static func main() async throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    let recorder = try Recorder(folder: dir, stopBackend: { preconditionFailure("duplicate stopCapture") })
    for (i, pair) in CommandLine.arguments.dropFirst(2).enumerated() {
      let input = try AVAudioFile(forReading: URL(fileURLWithPath: pair))
      let format = input.processingFormat
      let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
      let offset = [0.0, 7.0, 36.0][i]
      while input.framePosition < input.length {
        let frame = input.framePosition
        try input.read(into: buf, frameCount: 512)
        let pts = 100.0 + offset + Double(frame) / format.sampleRate
        var info = CMSampleTimingInfo(
          duration: CMTime(value: 1, timescale: Int32(format.sampleRate)),
          presentationTimeStamp: CMTime(seconds: pts, preferredTimescale: 480000),
          decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        let code = CMSampleBufferCreate(
          allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil,
          refcon: nil, formatDescription: format.formatDescription,
          sampleCount: Int(buf.frameLength), sampleTimingEntryCount: 1, sampleTimingArray: &info,
          sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample)
        guard code == 0, let sample else { throw Problem("sample \(code)") }
        let status = CMSampleBufferSetDataBufferFromAudioBufferList(
          sample, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0,
          bufferList: buf.audioBufferList)
        guard status == 0 else { throw Problem("pcm \(status)") }
        CMSampleBufferSetDataReady(sample)
        try recorder.tracks[i % 2].append(sample, elapsed: pts - 100, hostStart: 100)
      }
    }
    recorder.backendDidStop(NSError(domain: SCStreamError.errorDomain, code: -3817))
    try await recorder.stop()
    try await recorder.stop()
  }
}
