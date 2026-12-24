import AppKit
import NenpiCore
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
  private let statusItem: NSStatusItem
  private let popover: NSPopover
  private let model: AppModel
  private let onOpenSettings: () -> Void
  private let onOpenUsage: () -> Void
  private var timerTask: Task<Void, Never>?

  init(icon: NSImage?, model: AppModel, onOpenSettings: @escaping () -> Void, onOpenUsage: @escaping () -> Void) {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    popover = NSPopover()
    self.model = model
    self.onOpenSettings = onOpenSettings
    self.onOpenUsage = onOpenUsage
    super.init()

    let button = statusItem.button
    button?.image = icon
    button?.image?.isTemplate = true
    button?.imagePosition = .imageOnly
    button?.target = self
    button?.action = #selector(handleStatusItemClick(_:))
    button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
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

  @objc private func handleStatusItemClick(_ sender: Any?) {
    let event = NSApp.currentEvent
    let isRightClick = event?.type == .rightMouseUp
      || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
    if isRightClick {
      showContextMenu()
    } else {
      togglePopover(sender)
    }
  }

  @objc private func togglePopover(_ sender: Any?) {
    if popover.isShown {
      closePopover()
    } else {
      showPopover()
    }
  }

  private func showContextMenu() {
    if popover.isShown {
      closePopover()
    }
    guard let button = statusItem.button else { return }
    let localization = model.localization
    let menu = NSMenu()
    let usageItem = NSMenuItem(
      title: localization.t("menu.usage"),
      action: #selector(openUsageFromMenu),
      keyEquivalent: ""
    )
    usageItem.target = self
    menu.addItem(usageItem)
    let settingsItem = NSMenuItem(
      title: localization.t("action.settings"),
      action: #selector(openSettingsFromMenu),
      keyEquivalent: ","
    )
    settingsItem.target = self
    menu.addItem(settingsItem)

    let dashboardsItem = NSMenuItem(title: localization.t("menu.dashboards"), action: nil, keyEquivalent: "")
    let dashboardsMenu = NSMenu()
    let links: [(String, String)] = [
      ("menu.commandCodeUsage", "https://commandcode.ai/usage"),
      ("menu.commandCodeBilling", "https://commandcode.ai/billing"),
      ("menu.openCodeConsole", "https://opencode.ai/console/workspace"),
      ("menu.deepSeekPlatform", "https://platform.deepseek.com/usage")
    ]
    for (key, address) in links {
      guard let url = URL(string: address) else { continue }
      let item = NSMenuItem(title: localization.t(key), action: #selector(openLinkFromMenu(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = url
      dashboardsMenu.addItem(item)
    }
    dashboardsItem.submenu = dashboardsMenu
    menu.addItem(dashboardsItem)
    menu.addItem(.separator())

    let quitItem = NSMenuItem(
      title: localization.t("menu.quit"),
      action: #selector(quitFromMenu),
      keyEquivalent: "q"
    )
    quitItem.target = self
    menu.addItem(quitItem)
    statusItem.menu = menu
    button.performClick(nil)
    statusItem.menu = nil
  }

  @objc private func openSettingsFromMenu() {
    closePopover()
    onOpenSettings()
  }

  @objc private func openUsageFromMenu() {
    closePopover()
    onOpenUsage()
  }

  @objc private func openLinkFromMenu(_ sender: NSMenuItem) {
    closePopover()
    guard let url = sender.representedObject as? URL else { return }
    NSWorkspace.shared.open(url)
  }

  @objc private func quitFromMenu() {
    NSApp.terminate(nil)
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
        await model.store.refreshAll()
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
