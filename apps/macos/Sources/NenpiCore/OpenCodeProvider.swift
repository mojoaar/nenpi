import Foundation

struct OpenCodeProvider: UsageProvider {
  let id = ProviderID.openCodeGo
  private let client: any HTTPClient
  private let endpoint: URL

  init(client: any HTTPClient, endpoint: URL = URL(string: "https://opencode.ai/zen/go/v1/usage")!) {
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
    let windows = response.windows
    guard !windows.isEmpty else { throw ProviderError.decode }

    return ProviderSnapshot(
      provider: id,
      planName: "Go",
      accountName: nil,
      windows: windows,
      updatedAt: now
    )
  }

  private struct UsageResponse: Decodable {
    let usage: Usage?

    var windows: [UsageWindow] {
      guard let usage else { return [] }
      let entries: [(WindowID, Window?)] = [
        (.rolling, usage.rolling),
        (.weekly, usage.weekly),
        (.monthly, usage.monthly)
      ]
      return entries.compactMap { id, window in
        guard let window else { return nil }
        return UsageWindow(
          id: id,
          value: .percent(window.percent),
          resetAt: window.resetsAt.map { Date(timeIntervalSince1970: $0 / 1000) },
          isLimited: window.limited ?? false
        )
      }
    }

    struct Usage: Decodable {
      let rolling: Window?
      let weekly: Window?
      let monthly: Window?
    }

    struct Window: Decodable {
      let percent: Double
      let limited: Bool?
      let resetsAt: Double?
    }
  }
}
