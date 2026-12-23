import Foundation

public enum DisplayStyle: String, CaseIterable, Sendable {
  case cards, focus, rings, dense

  public var labelKey: String { "display.\(rawValue)" }
}

public extension ProviderSnapshot {
  var focusWindow: UsageWindow? {
    var best: UsageWindow?
    for window in windows {
      guard let current = best else {
        best = window
        continue
      }
      if rank(window) > rank(current) {
        best = window
      }
    }
    return best
  }

  private func rank(_ window: UsageWindow) -> (Int, Double) {
    let levelRank: Int
    switch window.level {
    case .normal: levelRank = 0
    case .warning: levelRank = 1
    case .reached: levelRank = 2
    }
    return (levelRank, window.fraction ?? -Double.infinity)
  }
}
