import AppKit
import NenpiCore
import SwiftUI

@MainActor
final class SettingsWindowController {
  private let model: AppModel
  private let notifications: NotificationController
  private let formState = SettingsFormState()
  private let launchAtLogin = LaunchAtLoginController(
    service: SystemLaunchAtLoginService(),
    isInstalledInApplications: LaunchAtLoginController.isBundleInApplications()
  )
  private var window: NSWindow?

  init(model: AppModel, notifications: NotificationController) {
    self.model = model
    self.notifications = notifications
  }

  func show() {
    model.reloadCredentialSources()
    launchAtLogin.refresh()
    let window = makeWindowIfNeeded()
    window.title = model.localization.t("settings.title")
    window.center()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  func refreshLaunchAtLogin() {
    launchAtLogin.refresh()
  }

  private func makeWindowIfNeeded() -> NSWindow {
    if let window { return window }
    let rootView = SettingsView(
      model: model,
      onLanguageChange: { [weak self] in
        guard let self else { return }
        self.window?.title = self.model.localization.t("settings.title")
      },
      form: formState,
      launchAtLogin: launchAtLogin,
      notifications: notifications
    )
    let hosting = NSHostingController(rootView: rootView)
    hosting.sizingOptions = [.preferredContentSize]
    let window = NSWindow(contentViewController: hosting)
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.title = model.localization.t("settings.title")
    let fitting = hosting.view.fittingSize
    window.setContentSize(NSSize(width: 420, height: max(fitting.height, 1)))
    window.center()
    self.window = window
    return window
  }
}
