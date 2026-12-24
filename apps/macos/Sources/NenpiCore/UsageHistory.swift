import Foundation

public struct UsageHistorySample: Codable, Equatable, Sendable {
  public let provider: ProviderID
  public let timestamp: Date
  public let monthlyUsed: Money
  public let monthlyCap: Money?
  public let monthlyResetAt: Date?

  public init(
    provider: ProviderID,
    timestamp: Date,
    monthlyUsed: Money,
    monthlyCap: Money?,
    monthlyResetAt: Date?
  ) {
    self.provider = provider
    self.timestamp = timestamp
    self.monthlyUsed = monthlyUsed
    self.monthlyCap = monthlyCap
    self.monthlyResetAt = monthlyResetAt
  }
}

public struct DailyUsageSpend: Identifiable, Equatable, Sendable {
  public let day: Date
  public let amount: Money

  public var id: Date { day }

  public init(day: Date, amount: Money) {
    self.day = day
    self.amount = amount
  }
}

public enum UsageHistoryAggregator {
  public static func dailySpend(samples: [UsageHistorySample], calendar: Calendar) -> [DailyUsageSpend] {
    let sorted = samples.sorted { $0.timestamp < $1.timestamp }
    var previous: UsageHistorySample?
    var totals: [Date: Decimal] = [:]
    for sample in sorted {
      var delta: Decimal = 0
      if let previous {
        if previous.monthlyResetAt == sample.monthlyResetAt {
          delta = max(Decimal(0), sample.monthlyUsed.amount - previous.monthlyUsed.amount)
        } else {
          delta = max(Decimal(0), sample.monthlyUsed.amount)
        }
      }
      if delta > 0 {
        let day = calendar.startOfDay(for: sample.timestamp)
        totals[day, default: 0] += delta
      }
      previous = sample
    }
    return totals.keys.sorted().map { day in
      DailyUsageSpend(day: day, amount: Money(amount: totals[day] ?? 0, currency: "USD"))
    }
  }
}

struct UsageHistoryStore: Sendable {
  let fileURL: URL

  init(fileURL: URL) {
    self.fileURL = fileURL
  }

  static func defaultFileURL() -> URL? {
    guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    return base
      .appendingPathComponent("Nenpi", isDirectory: true)
      .appendingPathComponent("history.json")
  }

  func load() -> [UsageHistorySample] {
    guard let data = try? Data(contentsOf: fileURL),
      let file = try? JSONDecoder().decode(HistoryFile.self, from: data)
    else {
      return []
    }
    return file.samples
  }

  func record(snapshot: ProviderSnapshot) {
    guard let window = snapshot.windows.first(where: { $0.id == .monthly }),
      case .money(let used, let cap, _) = window.value
    else { return }
    var samples = load()
    if let last = samples.last(where: { $0.provider == snapshot.provider }),
      last.timestamp == snapshot.updatedAt
    {
      return
    }
    samples.append(UsageHistorySample(
      provider: snapshot.provider,
      timestamp: snapshot.updatedAt,
      monthlyUsed: used,
      monthlyCap: cap,
      monthlyResetAt: window.resetAt
    ))
    let cutoff = snapshot.updatedAt.addingTimeInterval(-90 * 24 * 60 * 60)
    samples = samples.filter { $0.timestamp >= cutoff }.sorted { $0.timestamp < $1.timestamp }
    save(samples)
  }

  func clear(provider: ProviderID) {
    let remaining = load().filter { $0.provider != provider }
    save(remaining)
  }

  func dailySpend(for provider: ProviderID, since: Date, calendar: Calendar) -> [DailyUsageSpend] {
    let samples = load().filter { $0.provider == provider }
    let start = calendar.startOfDay(for: since)
    return UsageHistoryAggregator.dailySpend(samples: samples, calendar: calendar)
      .filter { $0.day >= start }
  }

  private func save(_ samples: [UsageHistorySample]) {
    let directory = fileURL.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    guard let data = try? JSONEncoder().encode(HistoryFile(samples: samples)) else { return }
    try? data.write(to: fileURL, options: .atomic)
  }

  private struct HistoryFile: Codable {
    let samples: [UsageHistorySample]
  }
}
