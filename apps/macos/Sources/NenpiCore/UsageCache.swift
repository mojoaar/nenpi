import Foundation

struct UsageCache: Sendable {
  let fileURL: URL

  init(fileURL: URL) {
    self.fileURL = fileURL
  }

  static func defaultFileURL() -> URL? {
    guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    return base
      .appendingPathComponent("Nenpi", isDirectory: true)
      .appendingPathComponent("cache.json")
  }

  struct Contents: Sendable {
    let snapshots: [ProviderID: ProviderSnapshot]
    let previous: [ProviderID: ProviderSnapshot]
  }

  func load() -> [ProviderID: ProviderSnapshot] {
    loadContents().snapshots
  }

  func loadContents() -> Contents {
    guard let data = try? Data(contentsOf: fileURL),
      let file = try? JSONDecoder().decode(CacheFile.self, from: data)
    else {
      return Contents(snapshots: [:], previous: [:])
    }
    return Contents(
      snapshots: Dictionary(uniqueKeysWithValues: file.snapshots.map { ($0.provider, $0) }),
      previous: Dictionary(uniqueKeysWithValues: (file.previous ?? []).map { ($0.provider, $0) })
    )
  }

  func save(_ snapshots: [ProviderID: ProviderSnapshot], previous: [ProviderID: ProviderSnapshot] = [:]) {
    let directory = fileURL.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let previousList = ProviderID.allCases.compactMap { previous[$0] }
    let file = CacheFile(
      snapshots: ProviderID.allCases.compactMap { snapshots[$0] },
      previous: previousList.isEmpty ? nil : previousList
    )
    guard let data = try? JSONEncoder().encode(file) else { return }
    try? data.write(to: fileURL, options: .atomic)
  }

  private struct CacheFile: Codable {
    let snapshots: [ProviderSnapshot]
    let previous: [ProviderSnapshot]?
  }
}
