import Foundation

@MainActor
final class BackgroundRefreshScheduler {
  private let scheduler: NSBackgroundActivityScheduler
  private let interval: TimeInterval
  private let tolerance: TimeInterval
  private let handler: @MainActor () async -> Void
  private var started = false

  init(
    identifier: String,
    interval: TimeInterval = 15 * 60,
    tolerance: TimeInterval = 5 * 60,
    handler: @escaping @MainActor () async -> Void
  ) {
    self.scheduler = NSBackgroundActivityScheduler(identifier: identifier)
    self.interval = interval
    self.tolerance = tolerance
    self.handler = handler
  }

  func start() {
    guard !started else { return }
    started = true
    scheduler.repeats = true
    scheduler.interval = interval
    scheduler.tolerance = tolerance
    scheduler.qualityOfService = .utility
    scheduler.schedule { [weak self] completion in
      Task { @MainActor in
        await self?.handler()
        completion(.finished)
      }
    }
  }

  func stop() {
    guard started else { return }
    started = false
    scheduler.invalidate()
  }
}
