import AppKit
import Carbon.HIToolbox

enum Bridge {
  static func prompt(_ file: URL) -> String {
    tr(.codexPrompt, file.path)
  }
  static func draft(_ file: URL) -> URL? {
    var c = URLComponents()
    c.scheme = "codex"
    c.host = "threads"
    c.path = "/new"
    c.queryItems = [URLQueryItem(name: "prompt", value: prompt(file))]
    c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return c.url
  }
  static var app: URL? {
    let local = URL(fileURLWithPath: "/Applications/ChatGPT.app")
    if Bundle(url: local)?.bundleIdentifier == "com.openai.codex" { return local }
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
  }
  static func open(_ file: URL, failure: @escaping (String) -> Void) {
    guard let app, let url = draft(file) else {
      failure(tr(.missingCodex))
      return
    }
    NSWorkspace.shared.open([url], withApplicationAt: app, configuration: .init()) { _, error in
      if let error { DispatchQueue.main.async { failure(error.localizedDescription) } }
    }
  }
}

final class Hotkey {
  private var ref: EventHotKeyRef?
  private var handler: EventHandlerRef?
  let action: () -> Void
  var enabled: Bool { ref != nil }
  init(_ action: @escaping () -> Void) {
    self.action = action
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let status = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, ptr in
        guard let ptr else { return OSStatus(eventNotHandledErr) }
        let key = Unmanaged<Hotkey>.fromOpaque(ptr).takeUnretainedValue()
        DispatchQueue.main.async { key.action() }
        return noErr
      }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    guard status == noErr else { return }
    let id = EventHotKeyID(signature: 0x5243_4150, id: 1)
    if RegisterEventHotKey(
      UInt32(kVK_ANSI_R), UInt32(cmdKey | shiftKey | optionKey), id, GetApplicationEventTarget(), 0,
      &ref) != noErr
    {
      ref = nil
    }
  }
  deinit {
    if let ref { UnregisterEventHotKey(ref) }
    if let handler { RemoveEventHandler(handler) }
  }
}
