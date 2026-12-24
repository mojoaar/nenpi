import Foundation

struct OpenCodeProvider: UsageProvider {
  let id = ProviderID.openCodeGo
  private let client: any HTTPClient
  private let endpoint: URL

  init(client: any HTTPClient, endpoint: URL = URL(string: "https://opencode.ai/inference/go/v1/usage")!) {
    self.client = client
    self.endpoint = endpoint
  }

  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "GET"
    request.setValue("Bearer \(credentials.apiKey)", forHTTPHeaderField: "Authorization")
    if let orgID = credentials.orgID {
      request.setValue(orgID, forHTTPHeaderField: "x-opencode-org-id")
    }

    let response = try await client.fetch(UsageResponse.self, request: request)
    let windows = response.windows(now: now)
    guard !windows.isEmpty else { throw ProviderError.decode }

    return ProviderSnapshot(
      provider: id,
      planName: nil,
      accountName: nil,
      windows: windows,
      updatedAt: now
    )
  }

  private struct UsageResponse: Decodable {
    let usage: Usage?

    func windows(now: Date) -> [UsageWindow] {
      guard let usage else { return [] }
      let entries: [(WindowID, Window?)] = [
        (.rolling, usage.rolling),
        (.weekly, usage.weekly),
        (.monthly, usage.monthly)
      ]
      return entries.compactMap { id, window in
        guard let window else { return nil }
        let resetDate = window.resetDate
        let expired = resetDate.map { $0 <= now } ?? false
        return UsageWindow(
          id: id,
          value: .percent(expired ? 0 : window.percent),
          resetAt: expired ? nil : resetDate,
          isLimited: expired ? false : window.isLimited
        )
      }
    }

    struct Usage: Decodable {
      let rolling: Window?
      let weekly: Window?
      let monthly: Window?

      private enum CodingKeys: String, CodingKey {
        case rolling, weekly, monthly
      }

      init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rolling = (try? container.decodeIfPresent(Window.self, forKey: .rolling)) ?? nil
        weekly = (try? container.decodeIfPresent(Window.self, forKey: .weekly)) ?? nil
        monthly = (try? container.decodeIfPresent(Window.self, forKey: .monthly)) ?? nil
      }
    }

    struct Window: Decodable {
      let percent: Double
      let resetDate: Date?
      let isLimited: Bool

      private enum CodingKeys: String, CodingKey {
        case percent, status, limited, resetsAt
      }

      init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        percent = try container.decode(Double.self, forKey: .percent)
        let status = try container.decodeIfPresent(String.self, forKey: .status)
        let limited = try container.decodeIfPresent(Bool.self, forKey: .limited)
        // Live API uses status "ok"/"rate-limited" and ISO resetsAt; keep the older fixture shape readable.
        isLimited = status.map { $0 == "rate-limited" } ?? limited ?? false
        if let text = try? container.decode(String.self, forKey: .resetsAt) {
          resetDate = ISO8601Parser.date(from: text)
        } else if let millis = try? container.decode(Double.self, forKey: .resetsAt),
          millis.isFinite, millis > 0
        {
          resetDate = Date(timeIntervalSince1970: millis / 1000)
        } else {
          resetDate = nil
        }
      }
    }
  }
}
