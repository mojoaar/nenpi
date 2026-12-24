import Foundation

public struct CommandCodeUsageSummary: Codable, Equatable, Sendable {
  public let periodBasis: String?
  public let periodStart: Date?
  public let totalCost: Money?
  public let totalCount: Int?
  public let completedCount: Int?
  public let failedCount: Int?
  public let totalTokens: Int?
  public let totalTokensIn: Int?
  public let totalTokensOut: Int?
  public let averageCost: Money?
  public let successRate: Double?

  public init(
    periodBasis: String? = nil,
    periodStart: Date? = nil,
    totalCost: Money? = nil,
    totalCount: Int? = nil,
    completedCount: Int? = nil,
    failedCount: Int? = nil,
    totalTokens: Int? = nil,
    totalTokensIn: Int? = nil,
    totalTokensOut: Int? = nil,
    averageCost: Money? = nil,
    successRate: Double? = nil
  ) {
    self.periodBasis = periodBasis
    self.periodStart = periodStart
    self.totalCost = totalCost
    self.totalCount = totalCount
    self.completedCount = completedCount
    self.failedCount = failedCount
    self.totalTokens = totalTokens
    self.totalTokensIn = totalTokensIn
    self.totalTokensOut = totalTokensOut
    self.averageCost = averageCost
    self.successRate = successRate
  }

  private enum CodingKeys: String, CodingKey {
    case periodBasis, periodStart, totalCost, totalCount, completedCount, failedCount
    case totalTokens, totalTokensIn, totalTokensOut, averageCost, successRate
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    periodBasis = (try? c.decodeIfPresent(String.self, forKey: .periodBasis)) ?? nil
    if let text = (try? c.decodeIfPresent(String.self, forKey: .periodStart)) ?? nil {
      periodStart = ISO8601Parser.date(from: text)
    } else {
      periodStart = nil
    }
    totalCost = ((try? c.decodeIfPresent(Decimal.self, forKey: .totalCost)) ?? nil).map {
      Money(amount: $0, currency: "USD")
    }
    totalCount = (try? c.decodeIfPresent(Int.self, forKey: .totalCount)) ?? nil
    completedCount = (try? c.decodeIfPresent(Int.self, forKey: .completedCount)) ?? nil
    failedCount = (try? c.decodeIfPresent(Int.self, forKey: .failedCount)) ?? nil
    totalTokens = (try? c.decodeIfPresent(Int.self, forKey: .totalTokens)) ?? nil
    totalTokensIn = (try? c.decodeIfPresent(Int.self, forKey: .totalTokensIn)) ?? nil
    totalTokensOut = (try? c.decodeIfPresent(Int.self, forKey: .totalTokensOut)) ?? nil
    averageCost = ((try? c.decodeIfPresent(Decimal.self, forKey: .averageCost)) ?? nil).map {
      Money(amount: $0, currency: "USD")
    }
    successRate = (try? c.decodeIfPresent(Double.self, forKey: .successRate)) ?? nil
  }
}

struct CommandCodeUsageSummaryClient: Sendable {
  private let client: any HTTPClient
  private let baseURL: URL

  init(client: any HTTPClient, baseURL: URL = URL(string: "https://api.commandcode.ai")!) {
    self.client = client
    self.baseURL = baseURL
  }

  func fetch(apiKey: String, orgID: String?, since: Date?) async throws -> CommandCodeUsageSummary {
    var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
    let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
    components.path = basePath + "/v1/usage/summary"
    var query: [URLQueryItem] = []
    if let orgID, !orgID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      query.append(URLQueryItem(name: "orgId", value: orgID))
    }
    if let since {
      query.append(URLQueryItem(name: "since", value: ISO8601Parser.string(from: since)))
    }
    if !query.isEmpty { components.queryItems = query }
    var request = URLRequest(url: components.url!)
    request.httpMethod = "GET"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    return try await client.fetch(CommandCodeUsageSummary.self, request: request)
  }
}
