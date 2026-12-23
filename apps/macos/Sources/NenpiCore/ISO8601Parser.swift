import Foundation

enum ISO8601Parser {
  static func date(from string: String) -> Date? {
    if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
      return date
    }
    return try? Date.ISO8601FormatStyle().parse(string)
  }
}
