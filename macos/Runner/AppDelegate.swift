import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  /// A scheduled SmartSync run works without a window or Dock icon.
  static var isHeadlessRun: Bool {
    let arguments = CommandLine.arguments
    return arguments.contains("--run-sync-id") || arguments.contains("--run-sync")
  }

  override func applicationWillFinishLaunching(_ notification: Notification) {
    if Self.isHeadlessRun {
      NSApp.setActivationPolicy(.prohibited)
    }
    super.applicationWillFinishLaunching(notification)
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    if Self.isHeadlessRun {
      for window in NSApp.windows {
        window.orderOut(nil)
      }
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
