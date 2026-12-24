import Foundation

public enum LimitAlertKind: String, Codable, Equatable, Sendable {
  case warning
  case reached
}

public struct LimitAlert: Equatable, Sendable, Identifiable {
  public let id: String
  public let provider: ProviderID
  public let windowID: WindowID
  public let kind: LimitAlertKind
  public let percent: Double?
  public let resetAt: Date?

  public init(
    id: String,
    provider: ProviderID,
    windowID: WindowID,
    kind: LimitAlertKind,
    percent: Double?,
    resetAt: Date?
  ) {
    self.id = id
    self.provider = provider
    self.windowID = windowID
    self.kind = kind
    self.percent = percent
    self.resetAt = resetAt
  }
}

public struct LimitAlertState: Codable, Equatable, Sendable {
  public struct WindowState: Codable, Equatable, Sendable {
    public var cycleKey: String
    public var warned: Bool
    public var reached: Bool

    public init(cycleKey: String, warned: Bool, reached: Bool) {
      self.cycleKey = cycleKey
      self.warned = warned
      self.reached = reached
    }
  }

  public var windows: [String: WindowState]

  public init(windows: [String: WindowState] = [:]) {
    self.windows = windows
  }
}

public struct LimitAlertStateStore: Sendable {
  private let defaults: UserDefaults
  private let key: String

  public init(defaults: UserDefaults = .standard, key: String = "limitAlertState") {
    self.defaults = defaults
    self.key = key
  }

  public func load() -> LimitAlertState {
    guard let data = defaults.data(forKey: key),
      let state = try? JSONDecoder().decode(LimitAlertState.self, from: data)
    else {
      return LimitAlertState()
    }
    return state
  }

  public func save(_ state: LimitAlertState) {
    guard let data = try? JSONEncoder().encode(state) else { return }
    defaults.set(data, forKey: key)
  }
}

public struct LimitAlertTracker: Sendable {
  public private(set) var state: LimitAlertState

  public init(state: LimitAlertState = LimitAlertState()) {
    self.state = state
  }

  public mutating func process(snapshots: [ProviderSnapshot], seedOnly: Bool = false) -> [LimitAlert] {
    var alerts: [LimitAlert] = []
    for snapshot in snapshots {
      alerts.append(contentsOf: process(snapshot: snapshot, seedOnly: seedOnly))
    }
    return alerts
  }

  public mutating func process(snapshot: ProviderSnapshot, seedOnly: Bool = false) -> [LimitAlert] {
    var alerts: [LimitAlert] = []
    for window in snapshot.windows {
      let key = "\(snapshot.provider.rawValue)|\(window.id.rawValue)"
      let cycleKey = window.resetAt.map { String(Int($0.timeIntervalSince1970)) } ?? "none"
      var current = state.windows[key]
      if current?.cycleKey != cycleKey {
        current = LimitAlertState.WindowState(cycleKey: cycleKey, warned: false, reached: false)
      }
      var windowState = current ?? LimitAlertState.WindowState(cycleKey: cycleKey, warned: false, reached: false)
      let level = window.level

      if seedOnly {
        if level == .warning || level == .reached { windowState.warned = true }
        if level == .reached { windowState.reached = true }
      } else {
        switch level {
        case .warning:
          if !windowState.warned && !windowState.reached {
            alerts.append(LimitAlert(
              id: "\(key)|warning|\(cycleKey)",
              provider: snapshot.provider,
              windowID: window.id,
              kind: .warning,
              percent: window.fraction.map { $0 * 100 },
              resetAt: window.resetAt
            ))
            windowState.warned = true
          }
        case .reached:
          if !windowState.reached {
            alerts.append(LimitAlert(
              id: "\(key)|reached|\(cycleKey)",
              provider: snapshot.provider,
              windowID: window.id,
              kind: .reached,
              percent: window.fraction.map { $0 * 100 },
              resetAt: window.resetAt
            ))
            windowState.reached = true
          }
          windowState.warned = true
        case .normal:
          break
        }
      }
      state.windows[key] = windowState
    }
    return alerts
  }
}
