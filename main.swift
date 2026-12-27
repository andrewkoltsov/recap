import AppKit

umask(0o077)
let smoke = CommandLine.arguments.contains("--smoke-test")
let root =
  smoke
  ? fm.temporaryDirectory.child(UUID().uuidString)
  : fm.homeDirectoryForCurrentUser.child("Library/Application Support/Recap")
UI.load(root)
let app = NSApplication.shared
let delegate = Recap(root: root, smoke: smoke)
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
