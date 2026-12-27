import AppKit
import Combine
import Foundation
import NenpiCore
import UserNotifications

@MainActor
final class NotificationController: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
  @Published private(set) var isEnabled: Bool
  @Published private(set) var noticeKey: String?

  private let model: AppModel
  private let center: UNUserNotificationCenter
  private let stateStore: LimitAlertStateStore
  private var tracker: LimitAlertTracker
  private var scheduler: BackgroundRefreshScheduler?
  private var permissionTask: Task<Void, Never>?
  private var requestGeneration = 0

  init(
    model: AppModel,
    center: UNUserNotificationCenter = .current(),
    stateStore: LimitAlertStateStore = LimitAlertStateStore()
  ) {
    self.model = model
    self.center = center
    self.stateStore = stateStore
    self.tracker = LimitAlertTracker(state: stateStore.load())
    self.isEnabled = model.limitNotificationsEnabled
    self.noticeKey = nil
    super.init()
    center.delegate = self
  }

  func start() {
    guard isEnabled else { return }
    Task { await configureForCurrentAuthorization() }
  }

  func setEnabled(_ enabled: Bool) {
    if enabled {
      startEnableFlow()
    } else {
      disable()
    }
  }

  func snapshotDidUpdate() {
    guard isEnabled else { return }
    let snapshots = model.store.cards.compactMap(\.snapshot)
    guard !snapshots.isEmpty else { return }
    let alerts = tracker.process(snapshots: snapshots)
    stateStore.save(tracker.state)
    for alert in alerts {
      deliver(alert)
    }
    Task { await syncResetNotifications() }
  }

  func openSystemSettings() {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
    NSWorkspace.shared.open(url)
  }

  private func configureForCurrentAuthorization() async {
    let settings = await center.notificationSettings()
    switch settings.authorizationStatus {
    case .authorized, .provisional, .ephemeral:
      if tracker.state.windows.isEmpty {
        seedTrackerFromCurrentSnapshots()
      }
      startScheduler()
      await syncResetNotifications()
    case .denied:
      disableState(noticeKey: "settings.notificationsDenied")
    case .notDetermined:
      disableState(noticeKey: nil)
    @unknown default:
      disableState(noticeKey: "settings.notificationsDenied")
    }
  }

  private func startEnableFlow() {
    noticeKey = nil
    requestGeneration += 1
    let generation = requestGeneration
    permissionTask?.cancel()
    permissionTask = Task { [weak self] in
      guard let self else { return }
      do {
        let granted = try await self.center.requestAuthorization(options: [.alert, .sound])
        guard self.requestGeneration == generation else { return }
        if granted {
          self.model.setLimitNotificationsEnabled(true)
          self.isEnabled = true
          self.noticeKey = nil
          self.seedTrackerFromCurrentSnapshots()
          self.startScheduler()
          await self.syncResetNotifications()
        } else {
          self.disableState(noticeKey: "settings.notificationsDenied")
        }
      } catch {
        guard self.requestGeneration == generation else { return }
        self.disableState(noticeKey: "settings.notificationsDenied")
      }
    }
  }

  private func disable() {
    requestGeneration += 1
    permissionTask?.cancel()
    permissionTask = nil
    disableState(noticeKey: nil)
  }

  private func disableState(noticeKey: String?) {
    model.setLimitNotificationsEnabled(false)
    isEnabled = false
    self.noticeKey = noticeKey
    scheduler?.stop()
    scheduler = nil
    center.removeAllPendingNotificationRequests()
  }

  private func seedTrackerFromCurrentSnapshots() {
    let snapshots = model.store.cards.compactMap(\.snapshot)
    guard !snapshots.isEmpty else { return }
    _ = tracker.process(snapshots: snapshots, seedOnly: true)
    stateStore.save(tracker.state)
  }

  private func startScheduler() {
    guard scheduler == nil else { return }
    let scheduler = BackgroundRefreshScheduler(identifier: "dev.mojoaar.nenpi.limit-refresh") { [weak self] in
      guard let self, self.isEnabled else { return }
      await self.model.store.refreshAll()
    }
    scheduler.start()
    self.scheduler = scheduler
  }

  private func deliver(_ alert: LimitAlert) {
    let localization = model.localization
    let content = UNMutableNotificationContent()
    content.title = localization.t(alert.provider.nameKey)
    content.subtitle = localization.t(alert.windowID.labelKey)
    switch alert.kind {
    case .warning:
      let percent = Formatters().usagePercent(alert.percent ?? 0)
      content.body = localization.t("notifications.warning", [percent])
    case .reached:
      content.body = localization.t("window.limitReached")
    }
    content.sound = .default
    let request = UNNotificationRequest(identifier: "limit-\(alert.id)", content: content, trigger: nil)
    center.add(request) { _ in }
  }

  private func syncResetNotifications() async {
    guard isEnabled else { return }
    let localization = model.localization
    let now = Date()
    var desired: [String: UNNotificationRequest] = [:]
    for snapshot in model.store.cards.compactMap(\.snapshot) {
      for window in snapshot.windows {
        guard window.level == .reached, let resetAt = window.resetAt, resetAt > now else { continue }
        let identifier = "reset-\(snapshot.provider.rawValue)-\(window.id.rawValue)-\(Int(resetAt.timeIntervalSince1970))"
        let content = UNMutableNotificationContent()
        content.title = localization.t(snapshot.provider.nameKey)
        content.subtitle = localization.t(window.id.labelKey)
        content.body = localization.t("notifications.reset")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, resetAt.timeIntervalSince(now)), repeats: false)
        desired[identifier] = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
      }
    }
    let pending = await center.pendingNotificationRequests()
    let pendingResetIDs = Set(pending.map(\.identifier).filter { $0.hasPrefix("reset-") })
    let desiredIDs = Set(desired.keys)
    let obsolete = pendingResetIDs.subtracting(desiredIDs)
    if !obsolete.isEmpty {
      center.removePendingNotificationRequests(withIdentifiers: Array(obsolete))
    }
    for (identifier, request) in desired where !pendingResetIDs.contains(identifier) {
      try? await center.add(request)
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound])
  }
}
