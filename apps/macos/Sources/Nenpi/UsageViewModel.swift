import Combine
import Foundation
import NenpiCore

@MainActor
final class UsageViewModel: ObservableObject {
  @Published var range: OpenCodeUsageRange = .d30
  @Published var commandPeriod: CommandCodeUsageSummary?
  @Published var commandToday: CommandCodeUsageSummary?
  @Published var openCodeExport: OpenCodeUsageExport?
  @Published var openCodeError: OpenCodeUsageHistoryError?
  @Published var isLoading = false
  @Published var openCodeLoading = false
  @Published var lastUpdated: Date?

  var isBusy: Bool { isLoading || openCodeLoading }

  func load(model: AppModel) async {
    isLoading = true
    openCodeLoading = true
    let now = Date()
    let todayStart = Calendar.current.startOfDay(for: now)
    let requestedRange = range

    async let period = model.fetchCommandCodeSummary(since: nil)
    async let today = model.fetchCommandCodeSummary(since: todayStart)
    async let export = model.fetchOpenCodeUsageHistory(range: requestedRange)

    let periodResult = await period
    let todayResult = await today
    let exportResult = await export
    if !Task.isCancelled {
      commandPeriod = periodResult
      commandToday = todayResult
      if range == requestedRange {
        apply(exportResult)
      }
      lastUpdated = Date()
    }
    isLoading = false
    openCodeLoading = false
  }

  func setRange(_ newRange: OpenCodeUsageRange, model: AppModel) {
    guard newRange != range else { return }
    range = newRange
    Task { await loadOpenCode(model: model) }
  }

  func loadOpenCode(model: AppModel) async {
    let requestedRange = range
    openCodeLoading = true
    openCodeError = nil
    openCodeExport = nil
    let result = await model.fetchOpenCodeUsageHistory(range: requestedRange)
    guard requestedRange == range, !Task.isCancelled else { return }
    apply(result)
    openCodeLoading = false
  }

  private func apply(_ result: Result<OpenCodeUsageExport, OpenCodeUsageHistoryError>) {
    switch result {
    case .success(let export):
      openCodeExport = export
      openCodeError = nil
    case .failure(let error):
      openCodeExport = nil
      openCodeError = error
    }
  }
}
