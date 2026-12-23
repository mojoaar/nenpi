import Foundation

public struct UsageSummary: Equatable, Sendable {
  public let limitsReached: Int
  public let providersNotRefreshing: Int

  public static func make(cards: [ProviderCardState]) -> UsageSummary {
    var limitsReached = 0
    var providersNotRefreshing = 0
    for card in cards {
      limitsReached += card.snapshot?.windows.filter(\.isExceeded).count ?? 0
      switch card.state {
      case .stale, .failed, .missingCredentials:
        providersNotRefreshing += 1
      case .loading, .ok:
        break
      }
    }
    return UsageSummary(limitsReached: limitsReached, providersNotRefreshing: providersNotRefreshing)
  }

  public var statusKey: String {
    switch (limitsReached > 0, providersNotRefreshing > 0) {
    case (true, true): return "status.both"
    case (true, false): return "status.limitReached"
    case (false, true): return "status.providerIssue"
    case (false, false): return "status.allClear"
    }
  }

  public var statusArguments: [String] {
    switch (limitsReached > 0, providersNotRefreshing > 0) {
    case (true, true): return ["\(limitsReached)", "\(providersNotRefreshing)"]
    case (true, false): return ["\(limitsReached)"]
    case (false, true): return ["\(providersNotRefreshing)"]
    case (false, false): return []
    }
  }
}
