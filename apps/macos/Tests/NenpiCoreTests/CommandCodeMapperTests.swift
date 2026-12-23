import Foundation
import Testing
@testable import NenpiCore

struct CommandCodeMapperTests {
  private func money(_ s: String) -> Money { Money(amount: Decimal(string: s)!, currency: "USD") }
  private let fixture = try! Data(contentsOf: TestPaths.fixturesDirectory.appendingPathComponent("commandcode_credits.json"))
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private func cents(_ d: Date) -> Double { d.timeIntervalSince1970 }

  @Test func planCatalog() {
    #expect(CommandCodePlans.monthlyPool(for: "individual-goat") == money("70"))
    #expect(CommandCodePlans.monthlyPool(for: "go") == money("10"))
    #expect(CommandCodePlans.monthlyPool(for: "individual-pro") == money("30"))
    #expect(CommandCodePlans.monthlyPool(for: "provider") == money("15"))
    #expect(CommandCodePlans.monthlyPool(for: "max") == money("150"))
    #expect(CommandCodePlans.monthlyPool(for: "ultra") == money("300"))
    #expect(CommandCodePlans.monthlyPool(for: "teams-pro") == money("40"))
    #expect(CommandCodePlans.monthlyPool(for: "mystery") == nil)
    #expect(CommandCodePlans.displayName(for: "individual-goat") == "GOAT")
    #expect(CommandCodePlans.displayName(for: "go") == "Go")
    #expect(CommandCodePlans.displayName(for: "mystery") == "mystery")
  }

  @Test func liveFixtureMapsAllWindowsForGoat() throws {
    let reset = Date(timeIntervalSince1970: 1_700_000_000)
    let snap = try CommandCodeMapper.snapshot(credits: fixture, planID: "individual-goat", subscriptionLimit: nil, billingResetAt: reset, accountName: "mojoaar", now: now)
    #expect(snap.provider == .commandCode); #expect(snap.planName == "GOAT"); #expect(snap.accountName == "mojoaar")
    #expect(snap.windows.map(\.id) == [.fiveHour, .weekly, .monthly])
    let five = snap.windows[0]
    #expect(five.value == .money(used: money("14.1937833337"), cap: money("14"), remaining: nil))
    #expect(five.isLimited); #expect(abs(cents(five.resetAt!) - 1_798_041_058.097) < 0.001)
    let weekly = snap.windows[1]
    #expect(weekly.value == .money(used: money("14.1937833337"), cap: money("35"), remaining: nil))
    #expect(!weekly.isLimited); #expect(abs(cents(weekly.resetAt!) - 1_798_627_858.097) < 0.001)
    let monthly = snap.windows[2]
    #expect(monthly.value == .money(used: money("14.1937833337"), cap: money("70"), remaining: money("55.8062166663")))
    #expect(monthly.resetAt == reset); #expect(!monthly.isLimited)
  }

  @Test func unknownPlanShowsRemainingCreditsAndSubscriptionLimitOverrides() throws {
    let unknown = try CommandCodeMapper.snapshot(credits: fixture, planID: nil, subscriptionLimit: nil, billingResetAt: nil, accountName: nil, now: now)
    #expect(unknown.planName == nil); #expect(unknown.windows.last?.value == .remainingCredits(money("55.8062166663")))
    let overridden = try CommandCodeMapper.snapshot(credits: fixture, planID: "individual-goat", subscriptionLimit: money("100"), billingResetAt: nil, accountName: nil, now: now)
    #expect(overridden.windows.last?.value == .money(used: money("44.1937833337"), cap: money("100"), remaining: money("55.8062166663")))
  }

  @Test func malformedWindowDoesNotDropOtherWindows() throws {
    let body = Data(#"{"windowLimits":{"fiveHour":{"used":"bad","cap":14},"weekly":{"used":1,"cap":5,"resetAt":"2026-12-28T00:00:00.000Z"}},"credits":{"monthlyCredits":2}}"#.utf8)
    let snap = try CommandCodeMapper.snapshot(credits: body, planID: "go", subscriptionLimit: nil, billingResetAt: nil, accountName: nil, now: now)
    #expect(snap.windows.map(\.id) == [.weekly, .monthly])
    #expect(snap.windows[0].resetAt == nil)
  }

  @Test func partialAndInvalidResponses() throws {
    let partial = Data(#"{"windowLimits":{"weekly":{"used":1,"cap":5}},"credits":{"monthlyCredits":2}}"#.utf8)
    let snap = try CommandCodeMapper.snapshot(credits: partial, planID: "go", subscriptionLimit: nil, billingResetAt: nil, accountName: nil, now: now)
    #expect(snap.windows.map(\.id) == [.weekly, .monthly]); #expect(snap.windows[0].resetAt == nil)
    for bad in [Data("{}".utf8), Data("not json".utf8)] {
      do {
        _ = try CommandCodeMapper.snapshot(credits: bad, planID: "go", subscriptionLimit: nil, billingResetAt: nil, accountName: nil, now: now)
        Issue.record("expected decode error for \(String(decoding: bad, as: UTF8.self))")
      } catch {
        #expect(error as? ProviderError == .decode)
      }
    }
  }
}
