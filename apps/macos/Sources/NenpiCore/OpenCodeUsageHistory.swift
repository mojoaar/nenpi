import Foundation

public enum OpenCodeUsageRange: String, CaseIterable, Sendable {
  case d7 = "7d"
  case d30 = "30d"
  case d90 = "90d"

  public var days: Int {
    switch self {
    case .d7: return 7
    case .d30: return 30
    case .d90: return 90
    }
  }

  public var labelKey: String { "usage.range.\(rawValue)" }
}

public struct OpenCodeDailyCost: Identifiable, Equatable, Sendable {
  public let day: String
  public let cost: Money
  public let requests: Int
  public let tokens: Int

  public var id: String { day }
}

public struct OpenCodeModelUsage: Identifiable, Equatable, Sendable {
  public let model: String
  public let provider: String?
  public let cost: Money
  public let requests: Int
  public let tokens: Int

  public var id: String { "\(provider ?? "")|\(model)" }
}

public struct OpenCodeUsageExport: Equatable, Sendable {
  public let workspaceName: String?
  public let days: [OpenCodeDailyCost]
  public let models: [OpenCodeModelUsage]
}

public enum OpenCodeUsageHistoryError: Error, Equatable, Sendable {
  case missingCredentials
  case permissionDenied
  case unauthorized
  case unavailable
}

struct OpenCodeUsageHistoryClient: Sendable {
  private let client: any HTTPClient
  private let meEndpoint: URL
  private let exportEndpoint: URL

  init(
    client: any HTTPClient,
    meEndpoint: URL = URL(string: "https://opencode.ai/console/api/v2/me")!,
    exportEndpoint: URL = URL(string: "https://opencode.ai/console/api/v2/usage/export")!
  ) {
    self.client = client
    self.meEndpoint = meEndpoint
    self.exportEndpoint = exportEndpoint
  }

  func fetch(apiKey: String, range: OpenCodeUsageRange) async throws -> OpenCodeUsageExport {
    let me: OpenCodeConsoleMe
    do {
      var request = URLRequest(url: meEndpoint)
      request.httpMethod = "GET"
      request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
      me = try await client.fetch(OpenCodeConsoleMe.self, request: request)
    } catch {
      throw mapError(error)
    }
    guard me.hasScope("usage:read") else { throw OpenCodeUsageHistoryError.permissionDenied }

    var components = URLComponents(url: exportEndpoint, resolvingAgainstBaseURL: false)!
    var query = [URLQueryItem(name: "range", value: range.rawValue)]
    if let memberID = me.memberID {
      query.append(URLQueryItem(name: "user_id", value: memberID))
    }
    components.queryItems = query
    var exportRequest = URLRequest(url: components.url!)
    exportRequest.httpMethod = "GET"
    exportRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    let data: Data
    do {
      data = try await client.fetchData(exportRequest)
    } catch {
      throw mapError(error)
    }
    guard let text = String(data: data, encoding: .utf8) else {
      throw OpenCodeUsageHistoryError.unavailable
    }
    return try Self.parseCSV(text, workspaceName: me.workspaceName)
  }

  private func mapError(_ error: Error) -> OpenCodeUsageHistoryError {
    guard let providerError = error as? ProviderError else { return .unavailable }
    switch providerError {
    case .unauthorized: return .unauthorized
    case .forbidden: return .permissionDenied
    default: return .unavailable
    }
  }

  static func parseCSV(_ text: String, workspaceName: String?) throws -> OpenCodeUsageExport {
    let rows = CSVParser.parse(text)
    guard let header = rows.first else { throw OpenCodeUsageHistoryError.unavailable }
    let columns = Dictionary(uniqueKeysWithValues: header.enumerated().map {
      ($1.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0)
    })
    guard let dayIndex = columns["day"],
      let costIndex = columns["cost_usd"],
      let requestsIndex = columns["requests"],
      let modelIndex = columns["model"]
    else {
      throw OpenCodeUsageHistoryError.unavailable
    }
    let providerIndex = columns["provider"]
    let inputIndex = columns["input_tokens"]
    let outputIndex = columns["output_tokens"]
    let cacheReadIndex = columns["cache_read_tokens"]
    let cacheWrite5mIndex = columns["cache_write_5m_tokens"]
    let cacheWrite1hIndex = columns["cache_write_1h_tokens"]

    var dayTotals: [String: (cost: Decimal, requests: Int, tokens: Int)] = [:]
    var modelTotals: [String: (model: String, provider: String?, cost: Decimal, requests: Int, tokens: Int)] = [:]

    func intValue(_ row: [String], _ index: Int?) -> Int {
      guard let index, row.indices.contains(index) else { return 0 }
      return Int(row[index].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    for row in rows.dropFirst() {
      guard row.indices.contains(dayIndex), row.indices.contains(costIndex),
        row.indices.contains(requestsIndex), row.indices.contains(modelIndex)
      else { continue }
      let day = row[dayIndex].trimmingCharacters(in: .whitespacesAndNewlines)
      guard !day.isEmpty, let cost = Decimal(string: row[costIndex].trimmingCharacters(in: .whitespacesAndNewlines)) else {
        continue
      }
      let requests = intValue(row, requestsIndex)
      let tokens = intValue(row, inputIndex) + intValue(row, outputIndex) + intValue(row, cacheReadIndex)
        + intValue(row, cacheWrite5mIndex) + intValue(row, cacheWrite1hIndex)
      var dayTotal = dayTotals[day] ?? (0, 0, 0)
      dayTotal.cost += cost
      dayTotal.requests += requests
      dayTotal.tokens += tokens
      dayTotals[day] = dayTotal

      let model = row[modelIndex].trimmingCharacters(in: .whitespacesAndNewlines)
      let provider = providerIndex.flatMap { row.indices.contains($0) ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil }
      let key = "\(provider ?? "")|\(model)"
      var modelTotal = modelTotals[key] ?? (model, provider?.isEmpty == true ? nil : provider, 0, 0, 0)
      modelTotal.cost += cost
      modelTotal.requests += requests
      modelTotal.tokens += tokens
      modelTotals[key] = modelTotal
    }

    let days = dayTotals.keys.sorted().map { day in
      let total = dayTotals[day]!
      return OpenCodeDailyCost(
        day: day,
        cost: Money(amount: total.cost, currency: "USD"),
        requests: total.requests,
        tokens: total.tokens
      )
    }
    let models = modelTotals.keys.compactMap { key -> OpenCodeModelUsage? in
      guard let total = modelTotals[key] else { return nil }
      return OpenCodeModelUsage(
        model: total.model,
        provider: total.provider,
        cost: Money(amount: total.cost, currency: "USD"),
        requests: total.requests,
        tokens: total.tokens
      )
    }.sorted { lhs, rhs in
      if lhs.cost.amount != rhs.cost.amount { return lhs.cost.amount > rhs.cost.amount }
      return lhs.model < rhs.model
    }
    return OpenCodeUsageExport(workspaceName: workspaceName, days: days, models: models)
  }
}

enum CSVParser {
  static func parse(_ text: String) -> [[String]] {
    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var inQuotes = false
    var scalars = Array(text.unicodeScalars)
    if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
    var index = 0
    while index < scalars.count {
      let scalar = scalars[index]
      if inQuotes {
        if scalar == "\"" {
          if index + 1 < scalars.count, scalars[index + 1] == "\"" {
            field.unicodeScalars.append("\"")
            index += 1
          } else {
            inQuotes = false
          }
        } else {
          field.unicodeScalars.append(scalar)
        }
      } else {
        switch scalar {
        case "\"":
          inQuotes = true
        case ",":
          row.append(field)
          field = ""
        case "\r":
          break
        case "\n":
          row.append(field)
          field = ""
          if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
          row = []
        default:
          field.unicodeScalars.append(scalar)
        }
      }
      index += 1
    }
    if !field.isEmpty || !row.isEmpty {
      row.append(field)
      if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
    }
    return rows
  }
}
