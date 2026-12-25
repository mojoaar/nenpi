import AppKit
import NenpiCore
import WidgetKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?
  private var model: AppModel?
  private var settingsWindowController: SettingsWindowController?
  private var usageWindowController: UsageWindowController?
  private var notificationController: NotificationController?
  private var pendingShowPopover = false

  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.isTemplate = true
    icon?.size = NSSize(width: 20, height: 20)

    let localeDirectory = (Bundle.main.resourceURL ?? Bundle.main.bundleURL)
      .appendingPathComponent("locales", isDirectory: true)
    let model = AppModel(localeDirectory: localeDirectory)
    model.onWidgetSettingsChanged = {
      WidgetCenter.shared.reloadAllTimelines()
    }
    WidgetCenter.shared.reloadAllTimelines()
    let notifications = NotificationController(model: model)
    let settings = SettingsWindowController(model: model, notifications: notifications)
    let usage = UsageWindowController(model: model)
    self.model = model
    notificationController = notifications
    settingsWindowController = settings
    usageWindowController = usage
    model.store.onSnapshotUpdated = { [weak self] _, _ in
      self?.model?.publishWidgetState()
      WidgetCenter.shared.reloadAllTimelines()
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
    if pendingShowPopover {
      pendingShowPopover = false
      statusItemController?.showPopover()
    }

    Task {
      await model.store.refreshAll()
      model.publishWidgetState()
      WidgetCenter.shared.reloadAllTimelines()
    }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard urls.contains(where: isShowURL) else { return }
    if let statusItemController {
      statusItemController.showPopover()
    } else {
      pendingShowPopover = true
    }
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    settingsWindowController?.refreshLaunchAtLogin()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  private func isShowURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "nenpi" else { return false }
    let host = url.host?.lowercased()
    return host == "show" || host == nil || host == ""
  }
}
