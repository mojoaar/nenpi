import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.isTemplate = true
    icon?.size = NSSize(width: 18, height: 18)

    statusItemController = StatusItemController(
      icon: icon,
      rootView: AnyView(Text("Nenpi").padding(24)),
      onOpenSettings: {}
    )
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }
}
