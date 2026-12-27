import AppKit

umask(0o077)
// The test mode exists only in Recap-smoke.app, which has no permissions to misuse.
#if SMOKE
  let smoke = true
#else
  let smoke = false
#endif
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
