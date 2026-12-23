import Foundation
import Testing
@testable import NenpiCore

private final class FakeLaunchAtLoginService: LaunchAtLoginService {
  var status: LaunchAtLoginStatus
  var registerError: Error?
  var unregisterError: Error?
  var statusAfterRegister: LaunchAtLoginStatus = .enabled
  var registerCalls = 0
  var unregisterCalls = 0

  init(status: LaunchAtLoginStatus) {
    self.status = status
  }

  func register() throws {
    registerCalls += 1
    if let registerError { throw registerError }
    status = statusAfterRegister
  }

  func unregister() throws {
    unregisterCalls += 1
    if let unregisterError { throw unregisterError }
    status = .notRegistered
  }
}

private struct FakeServiceError: LocalizedError {
  let errorDescription: String?
}

struct LaunchAtLoginTests {
  @Test @MainActor func mapsInitialStatuses() {
    let enabled = LaunchAtLoginController(service: FakeLaunchAtLoginService(status: .enabled), isInstalledInApplications: true)
    #expect(enabled.isEnabled)
    #expect(enabled.noticeKey == nil)

    let approval = LaunchAtLoginController(service: FakeLaunchAtLoginService(status: .requiresApproval), isInstalledInApplications: true)
    #expect(approval.isEnabled)
    #expect(approval.noticeKey == "settings.launchAtLoginRequiresApproval")

    for status in [LaunchAtLoginStatus.notFound, .notRegistered] {
      let off = LaunchAtLoginController(service: FakeLaunchAtLoginService(status: status), isInstalledInApplications: true)
      #expect(!off.isEnabled)
      #expect(off.noticeKey == nil)
    }
  }

  @Test @MainActor func registerSuccessEnables() {
    let service = FakeLaunchAtLoginService(status: .notRegistered)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)

    controller.set(true)

    #expect(service.registerCalls == 1)
    #expect(controller.isEnabled)
    #expect(controller.errorKey == nil)
    #expect(controller.errorDetail == nil)
    #expect(controller.noticeKey == nil)
  }

  @Test @MainActor func registerRequiresApprovalShowsNotice() {
    let service = FakeLaunchAtLoginService(status: .notRegistered)
    service.statusAfterRegister = .requiresApproval
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)

    controller.set(true)

    #expect(controller.isEnabled)
    #expect(controller.noticeKey == "settings.launchAtLoginRequiresApproval")
    #expect(controller.errorKey == nil)
  }

  @Test @MainActor func registerErrorSurfacesDetail() {
    let service = FakeLaunchAtLoginService(status: .notRegistered)
    service.registerError = FakeServiceError(errorDescription: "Operation not permitted")
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)

    controller.set(true)

    #expect(controller.errorKey == "settings.launchAtLoginError")
    #expect(controller.errorDetail == "Operation not permitted")
    #expect(!controller.isEnabled)
  }

  @Test @MainActor func outsideApplicationsIsGuarded() {
    let service = FakeLaunchAtLoginService(status: .notRegistered)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: false)

    controller.set(true)

    #expect(service.registerCalls == 0)
    #expect(controller.errorKey == "settings.launchAtLoginNeedsApplications")
    #expect(!controller.isEnabled)
  }

  @Test @MainActor func unregisterSuccessAndFailure() {
    let service = FakeLaunchAtLoginService(status: .enabled)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)
    controller.set(false)
    #expect(service.unregisterCalls == 1)
    #expect(!controller.isEnabled)

    let failing = FakeLaunchAtLoginService(status: .enabled)
    failing.unregisterError = FakeServiceError(errorDescription: "Operation not permitted")
    let failingController = LaunchAtLoginController(service: failing, isInstalledInApplications: true)
    failingController.set(false)
    #expect(failing.unregisterCalls == 1)
    #expect(failingController.isEnabled)
    #expect(failingController.errorKey == "settings.launchAtLoginError")
    #expect(failingController.errorDetail == "Operation not permitted")
  }

  @Test @MainActor func requiresApprovalToggleOffClearsNotice() {
    let service = FakeLaunchAtLoginService(status: .requiresApproval)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)

    controller.set(false)

    #expect(service.unregisterCalls == 1)
    #expect(!controller.isEnabled)
    #expect(controller.noticeKey == nil)
  }

  @Test @MainActor func enabledToggleOnDoesNotReRegister() {
    let service = FakeLaunchAtLoginService(status: .enabled)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)

    controller.set(true)

    #expect(service.registerCalls == 0)
    #expect(controller.isEnabled)
  }

  @Test @MainActor func recognizesApplicationsFolder() {
    #expect(LaunchAtLoginController.isBundleInApplications(URL(fileURLWithPath: "/Applications/Nenpi.app")))
    #expect(!LaunchAtLoginController.isBundleInApplications(URL(fileURLWithPath: "/Volumes/extdev/private/nenpi/dist/Nenpi.app")))
  }

  @Test @MainActor func refreshUpdatesStatusAfterExternalChange() {
    let service = FakeLaunchAtLoginService(status: .requiresApproval)
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)
    #expect(controller.isEnabled)
    #expect(controller.noticeKey == "settings.launchAtLoginRequiresApproval")

    service.status = .enabled
    controller.refresh()
    #expect(controller.isEnabled)
    #expect(controller.noticeKey == nil)

    service.status = .notRegistered
    controller.refresh()
    #expect(!controller.isEnabled)
    #expect(controller.noticeKey == nil)
  }

  @Test @MainActor func refreshClearsPriorError() {
    let service = FakeLaunchAtLoginService(status: .notRegistered)
    service.registerError = FakeServiceError(errorDescription: "Operation not permitted")
    let controller = LaunchAtLoginController(service: service, isInstalledInApplications: true)
    controller.set(true)
    #expect(controller.errorKey == "settings.launchAtLoginError")

    service.status = .notRegistered
    controller.refresh()

    #expect(controller.errorKey == nil)
    #expect(controller.errorDetail == nil)
    #expect(!controller.isEnabled)
  }
}
