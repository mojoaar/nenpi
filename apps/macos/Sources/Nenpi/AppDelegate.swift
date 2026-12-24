import AppKit
import NenpiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?
  private var model: AppModel?
  private var settingsWindowController: SettingsWindowController?
  private var usageWindowController: UsageWindowController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.isTemplate = true
    icon?.size = NSSize(width: 20, height: 20)

    let localeDirectory = (Bundle.main.resourceURL ?? Bundle.main.bundleURL)
      .appendingPathComponent("locales", isDirectory: true)
    let model = AppModel(localeDirectory: localeDirectory)
    let settings = SettingsWindowController(model: model)
    let usage = UsageWindowController(model: model)
    self.model = model
    settingsWindowController = settings
    usageWindowController = usage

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
