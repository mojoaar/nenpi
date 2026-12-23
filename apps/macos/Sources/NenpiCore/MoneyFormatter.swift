import Foundation

struct CurrencyConverter: Sendable {
  let convert: @Sendable (Money) -> Money
  static let identity = CurrencyConverter { $0 }
}

struct MoneyFormatter: Sendable {
  let converter: CurrencyConverter

  init(converter: CurrencyConverter = .identity) {
    self.converter = converter
  }

  func string(from money: Money) -> String {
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
