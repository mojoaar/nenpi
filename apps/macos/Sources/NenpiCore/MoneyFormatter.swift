import Foundation

private final class MoneyFormatCache: @unchecked Sendable {
  private let lock = NSLock()
  private var formatters: [String: NumberFormatter] = [:]

  func string(from money: Money) -> String {
    lock.lock()
    defer { lock.unlock() }
    let formatter: NumberFormatter
    if let cached = formatters[money.currency] {
      formatter = cached
    } else {
      let created = NumberFormatter()
      created.locale = Locale(identifier: "en_US")
      created.numberStyle = .currency
      created.currencyCode = money.currency
      created.minimumFractionDigits = 2
      created.maximumFractionDigits = 2
      formatters[money.currency] = created
      formatter = created
    }
    return formatter.string(from: NSDecimalNumber(decimal: money.amount))
      ?? "\(money.amount) \(money.currency)"
  }
}

private let sharedMoneyFormatCache = MoneyFormatCache()

public struct CurrencyConverter: Sendable {
  public let convert: @Sendable (Money) -> Money
  public static let identity = CurrencyConverter { $0 }

  public init(convert: @escaping @Sendable (Money) -> Money) {
    self.convert = convert
  }
}

public struct MoneyFormatter: Sendable {
  public let converter: CurrencyConverter

  public init(converter: CurrencyConverter = .identity) {
    self.converter = converter
  }

  public func string(from money: Money) -> String {
    sharedMoneyFormatCache.string(from: converter.convert(money))
  }
}
