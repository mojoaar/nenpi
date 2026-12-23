import Foundation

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
    let converted = converter.convert(money)
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .currency
    formatter.currencyCode = converted.currency
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = 2
    return formatter.string(from: NSDecimalNumber(decimal: converted.amount)) ?? "\(converted.amount) \(converted.currency)"
  }
}
