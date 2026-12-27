import AVFoundation
import AppKit
import ScreenCaptureKit

// Starting and stopping a recording.
extension Recap {
  func observe(_ r: Recorder) {
    recorder = r
    r.onEnd = { [weak self, weak r] in
      guard let self, let r, self.recorder === r else { return }
      if self.transitioning { self.endedDuringStart = true } else { self.stop() }
    }
  }
  func toggle() {
    guard !smoke, !transitioning, !confirming, Date().timeIntervalSince(lastToggle) > 0.6 else {
      return
    }
    lastToggle = Date()
    if recorder != nil {
      stop()
      return
    }
    if let free = Disk.free(store.calls), free < Disk.minimumToStart {
      alert(tr(.diskFull), tr(.diskFullDetail, Disk.text(free)))
      return
    }
    transitioning = true
    warning = nil
    lastFailure = nil
    endedDuringStart = false
    diskLow = false
    diskCheckedAt = .distantPast
    refresh()
    Task { @MainActor in
      defer {
        transitioning = false
        if endedDuringStart && recorder != nil { stop() } else { refresh() }
      }
      if !UserDefaults.standard.bool(forKey: "consent") {
        guard
          alert(
            tr(.consentTitle),
            tr(.consent),
            [tr(.consentStart), tr(.cancel)])
        else { return }
        UserDefaults.standard.set(true, forKey: "consent")
      }
      guard await AVCaptureDevice.requestAccess(for: .audio) else {
        need("Microphone", tr(.allowMic))
        return
      }
      guard AVCaptureDevice.default(for: .audio) != nil else {
        alert(tr(.noMic), tr(.connectMic))
        return
      }
      let content: SCShareableContent
      do {
        content = try await SCShareableContent.excludingDesktopWindows(
          true, onScreenWindowsOnly: true)
      } catch {
        need(
          "ScreenCapture",
          tr(.allowSystem, error.localizedDescription)
        )
        return
      }
      guard
        let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
          ?? content.displays.first
      else {
        alert(tr(.noDisplay), tr(.displayDetail))
        return
      }
      do {
        let r = try Recorder(folder: store.newCall())
        observe(r)
        refresh()
        try await r.begin(display)
        if endedDuringStart { return }
        activity = ProcessInfo.processInfo.beginActivity(
          options: [.userInitiated, .idleSystemSleepDisabled], reason: tr(.activity))
      } catch {
        let message = error.localizedDescription
        if let r = recorder {
          try? await r.stop()
          try? message.write(to: r.folder.child("error.txt"), atomically: true, encoding: .utf8)
          recorder = nil
        }
        lastFailure = message
        alert(
          tr(.startFailed),
          message + tr(.checkAccess))
      }
    }
  }
  @objc func sleeping() {
    if recorder != nil && !transitioning { stop(tr(.sleep)) }
  }
  func stop(_ reason: String? = nil) {
    guard let r = recorder, !transitioning else { return }
    transitioning = true
    r.onEnd = nil
    refresh()
    Task { @MainActor in
      var failure = reason
      do { try await r.stop() } catch {
        failure = [reason, error.localizedDescription].compactMap { $0 }.joined(separator: "\n")
      }
      if let activity {
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
      }
      recorder = nil
      transitioning = false
      warning = nil
      store.enqueue(r.folder)
      if let failure {
        lastFailure = failure
        alert(tr(.interrupted), failure + tr(.saved))
      }
      if exitAfterStop { NSApp.reply(toApplicationShouldTerminate: true) }
      refresh()
    }
  }
  // Called twice a second while recording. Stop in time to save what there is.
  func checkDisk() {
    guard !smoke, Date().timeIntervalSince(diskCheckedAt) > 20 else { return }
    diskCheckedAt = Date()
    guard let free = Disk.free(store.calls) else { return }
    diskLow = free < Disk.minimumToStart
    if free < Disk.minimumToContinue {
      DispatchQueue.main.async { self.stop(tr(.diskStopped)) }
    }
  }
}
