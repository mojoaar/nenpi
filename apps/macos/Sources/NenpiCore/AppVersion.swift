import Foundation

public enum AppVersion {
  public static func display(shortVersion: String?) -> String {
    let trimmed = shortVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? "dev" : trimmed
  }
}
