import AppKit
import NenpiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?
  private var model: AppModel?
  private var settingsWindowController: SettingsWindowController?
  private var usageWindowController: UsageWindowController?
  private var notificationController: NotificationController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.isTemplate = true
    icon?.size = NSSize(width: 20, height: 20)

    let localeDirectory = (Bundle.main.resourceURL ?? Bundle.main.bundleURL)
      .appendingPathComponent("locales", isDirectory: true)
    let model = AppModel(localeDirectory: localeDirectory)
    let notifications = NotificationController(model: model)
    let settings = SettingsWindowController(model: model, notifications: notifications)
    let usage = UsageWindowController(model: model)
    self.model = model
    notificationController = notifications
    settingsWindowController = settings
    usageWindowController = usage
    model.store.onSnapshotUpdated = { [weak self] _, _ in
      self?.notificationController?.snapshotDidUpdate()
    }
    notifications.start()

    statusItemController = StatusItemController(
      icon: icon,
      model: model,
      onOpenSettings: { [weak self] in
        self?.statusItemController?.closePopover()
        self?.settingsWindowController?.show()
      },
      onOpenUsage: { [weak self] in
        self?.statusItemController?.closePopover()
        self?.usageWindowController?.show()
      }
    )

    Task { await model.store.refreshAll() }
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    settingsWindowController?.refreshLaunchAtLogin()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }
}
