import AppKit
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
  private let statusItem: NSStatusItem
  private let popover: NSPopover
  private let hostingController: NSHostingController<AnyView>
  private let onOpenSettings: () -> Void

  init(icon: NSImage?, rootView: AnyView, onOpenSettings: @escaping () -> Void) {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    popover = NSPopover()
    hostingController = NSHostingController(rootView: rootView)
    self.onOpenSettings = onOpenSettings
    super.init()

    let button = statusItem.button
    button?.image = icon
    button?.image?.isTemplate = true
    button?.imagePosition = .imageOnly
    button?.target = self
    button?.action = #selector(togglePopover(_:))
    button?.setAccessibilityLabel("Nenpi")

    popover.behavior = .transient
    popover.delegate = self
    popover.contentViewController = hostingController
    let fittingSize = hostingController.view.fittingSize
    popover.contentSize = fittingSize.width > 0 && fittingSize.height > 0
      ? fittingSize
      : NSSize(width: 320, height: 200)
  }

  @objc private func togglePopover(_ sender: Any?) {
    if popover.isShown {
      closePopover()
    } else {
      showPopover()
    }
  }

  func showPopover() {
    guard let button = statusItem.button else { return }
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    NSApp.activate(ignoringOtherApps: true)
  }

  func closePopover() {
    popover.performClose(nil)
  }
}
