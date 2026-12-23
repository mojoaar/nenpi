import AppKit
import NenpiCore
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
  private let statusItem: NSStatusItem
  private let popover: NSPopover
  private let model: AppModel
  private var timerTask: Task<Void, Never>?

  init(icon: NSImage?, model: AppModel, onOpenSettings: @escaping () -> Void) {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    popover = NSPopover()
    self.model = model
    super.init()

    let button = statusItem.button
    button?.image = icon
    button?.image?.isTemplate = true
    button?.imagePosition = .imageOnly
    button?.target = self
    button?.action = #selector(togglePopover(_:))
    button?.setAccessibilityLabel("Nenpi")

    let root = PopoverView(
      model: model,
      onOpenSettings: onOpenSettings,
      onHeightChange: { [weak self] height in
        self?.updateContentHeight(height)
      }
    )
    let hostingController = NSHostingController(rootView: AnyView(root))
    hostingController.sizingOptions = [.preferredContentSize]
    popover.behavior = .transient
    popover.delegate = self
    popover.contentViewController = hostingController
    hostingController.view.layoutSubtreeIfNeeded()
    let fittingSize = hostingController.view.fittingSize
    popover.contentSize = fittingSize.width > 0 && fittingSize.height > 0
      ? fittingSize
      : NSSize(width: 352, height: 240)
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
    Task { await model.store.refreshIfStale() }
    timerTask?.cancel()
    timerTask = Task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(60))
        if Task.isCancelled { return }
        await model.store.refreshIfStale()
      }
    }
  }

  func closePopover() {
    stopTimer()
    popover.performClose(nil)
  }

  func popoverDidClose(_ notification: Notification) {
    stopTimer()
  }

  private func stopTimer() {
    timerTask?.cancel()
    timerTask = nil
  }

  private func updateContentHeight(_ height: CGFloat) {
    guard height.isFinite, height > 0 else { return }
    let size = NSSize(width: 352, height: ceil(height))
    if abs(popover.contentSize.height - size.height) > 0.5
      || abs(popover.contentSize.width - size.width) > 0.5
    {
      popover.contentSize = size
    }
  }
}
