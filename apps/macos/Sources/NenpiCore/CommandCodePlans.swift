import Foundation

enum CommandCodePlans {
  private static let pools: [String: (amount: Decimal, name: String)] = [
    "go": (10, "Go"),
    "gov1": (10, "Go"),
    "goat": (100, "GOAT"),
    "pro": (110, "Pro"),
    "prov1": (80, "Pro"),
    "provider": (15, "Provider"),
    "max": (150, "Max 10x"),
    "max10x": (150, "Max 10x"),
    "ultra": (300, "Max 20x"),
    "max20x": (300, "Max 20x"),
    "teamspro": (40, "Team Pro")
  ]

  static func monthlyPool(for planID: String) -> Money? {
    guard let entry = pools[normalize(planID)] else { return nil }
    return Money(amount: entry.amount, currency: "USD")
  }

  static func displayName(for planID: String) -> String {
    pools[normalize(planID)]?.name ?? planID
  }

  static func normalize(_ planID: String) -> String {
    var value = planID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    for prefix in ["individual-", "personal-"] where value.hasPrefix(prefix) {
      value.removeFirst(prefix.count)
      break
    }
    return String(value.filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
  }
}
