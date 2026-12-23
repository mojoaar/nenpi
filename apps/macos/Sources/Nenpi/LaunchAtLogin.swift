import Combine
import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginController: ObservableObject {
  @Published var isEnabled: Bool
  @Published var errorKey: String?

  private let service: SMAppService

  init(service: SMAppService = .mainApp) {
    self.service = service
    self.isEnabled = service.status == .enabled
  }

  func set(_ on: Bool) {
    errorKey = nil
    do {
      if on {
        try service.register()
      } else {
        try service.unregister()
      }
      isEnabled = service.status == .enabled
    } catch {
      errorKey = "settings.launchAtLoginError"
      isEnabled = service.status == .enabled
    }
  }
}
