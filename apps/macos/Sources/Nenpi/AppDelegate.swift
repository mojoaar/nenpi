import AppKit
import NenpiCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItemController: StatusItemController?
  private var model: AppModel?
  private var settingsWindowController: SettingsWindowController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let icon = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.isTemplate = true
    icon?.size = NSSize(width: 18, height: 18)

    let localeDirectory = (Bundle.main.resourceURL ?? Bundle.main.bundleURL)
      .appendingPathComponent("locales", isDirectory: true)
    let model = AppModel(localeDirectory: localeDirectory)
    let settings = SettingsWindowController(model: model)
    self.model = model
    settingsWindowController = settings

    let placeholder = AnyView(
      VStack(spacing: 12) {
        Text("Nenpi")
          .font(.headline)
        Button(model.localization.t("action.settings")) {
          settings.show()
        }
      }
      .padding(24)
    )

    statusItemController = StatusItemController(
      icon: icon,
      rootView: placeholder,
      onOpenSettings: { settings.show() }
    )

    Task { await model.store.refreshAll() }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }
}
