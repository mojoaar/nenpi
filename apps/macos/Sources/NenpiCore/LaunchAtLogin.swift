import Combine
import Foundation
import os

public enum LaunchAtLoginStatus: Equatable, Sendable {
  case enabled
  case requiresApproval
  case notFound
  case notRegistered
}

public protocol LaunchAtLoginService {
  var status: LaunchAtLoginStatus { get }
  func register() throws
  func unregister() throws
}

@MainActor
public final class LaunchAtLoginController: ObservableObject {
  @Published public private(set) var isEnabled: Bool
  @Published public private(set) var errorKey: String?
  @Published public private(set) var errorDetail: String?
  @Published public private(set) var noticeKey: String?

  private let service: any LaunchAtLoginService
  private let isInstalledInApplications: Bool
  private let logger = Logger(subsystem: "dev.mojoaar.nenpi", category: "LaunchAtLogin")

  public init(service: any LaunchAtLoginService, isInstalledInApplications: Bool) {
    self.service = service
    self.isInstalledInApplications = isInstalledInApplications
    let status = service.status
    self.isEnabled = status == .enabled || status == .requiresApproval
    self.errorKey = nil
    self.errorDetail = nil
    self.noticeKey = status == .requiresApproval ? "settings.launchAtLoginRequiresApproval" : nil
  }

  public static func isBundleInApplications(_ bundleURL: URL = Bundle.main.bundleURL) -> Bool {
    bundleURL.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent().path == "/Applications"
  }

  public func refresh() {
    errorKey = nil
    errorDetail = nil
    apply(service.status)
  }

  public func set(_ on: Bool) {
    errorKey = nil
    errorDetail = nil
    noticeKey = nil

    if on {
      guard isInstalledInApplications else {
        errorKey = "settings.launchAtLoginNeedsApplications"
        apply(service.status)
        return
      }
      if service.status != .enabled && service.status != .requiresApproval {
        do {
          try service.register()
        } catch {
          record(error, action: "register")
        }
      }
    } else if service.status != .notRegistered && service.status != .notFound {
      do {
        try service.unregister()
      } catch {
        record(error, action: "unregister")
      }
    }
    apply(service.status)
  }

  private func apply(_ status: LaunchAtLoginStatus) {
    isEnabled = status == .enabled || status == .requiresApproval
    noticeKey = status == .requiresApproval ? "settings.launchAtLoginRequiresApproval" : nil
  }

  private func record(_ error: Error, action: String) {
    errorKey = "settings.launchAtLoginError"
    errorDetail = error.localizedDescription
    logger.error("Launch at login \(action, privacy: .public) failed: \(String(describing: error), privacy: .public)")
  }
}
