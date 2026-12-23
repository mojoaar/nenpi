import Foundation
import NenpiCore
import ServiceManagement

struct SystemLaunchAtLoginService: LaunchAtLoginService {
  private let service: SMAppService

  init(service: SMAppService = .mainApp) {
    self.service = service
  }

  var status: LaunchAtLoginStatus {
    switch service.status {
    case .enabled:
      return .enabled
    case .requiresApproval:
      return .requiresApproval
    case .notFound:
      return .notFound
    case .notRegistered:
      return .notRegistered
    @unknown default:
      return .notRegistered
    }
  }

  func register() throws {
    try service.register()
  }

  func unregister() throws {
    try service.unregister()
  }
}
