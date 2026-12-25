// Hide Ghostty if it is frontmost and visible; otherwise unhide and activate it.
// Prints "hidden" or "shown". Build: swiftc -O dinky/ghostty-vis.swift -o ~/.config/dinky/ghostty-vis
import AppKit

let id = "com.mitchellh.ghostty"
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else {
    print("launch")
    exit(1)
}
if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id && !app.isHidden {
    app.hide()
    print("hidden")
} else {
    app.unhide()
    app.activate()
    print("shown")
}
