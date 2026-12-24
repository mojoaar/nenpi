import AppKit
import NenpiCore
import SwiftUI

@MainActor
final class UsageWindowController {
  private let model: AppModel
  private let state = UsageViewModel()
  private var window: NSWindow?

  init(model: AppModel) {
    self.model = model
  }

  func show() {
    let window = makeWindowIfNeeded()
    window.title = model.localization.t("usage.title")
    window.center()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    Task { await state.load(model: model) }
  }

  private func makeWindowIfNeeded() -> NSWindow {
    if let window { return window }
    let rootView = UsageView(
      model: model,
      state: state,
      onLanguageChange: { [weak self] in
        guard let self else { return }
        self.window?.title = self.model.localization.t("usage.title")
      }
    )
    let hosting = NSHostingController(rootView: rootView)
    let window = NSWindow(contentViewController: hosting)
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 620, height: 480)
    window.setContentSize(NSSize(width: 720, height: 600))
    window.title = model.localization.t("usage.title")
    window.center()
    self.window = window
    return window
  }
}
