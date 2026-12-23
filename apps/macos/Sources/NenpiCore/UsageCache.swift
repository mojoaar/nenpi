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

  func load() -> [ProviderID: ProviderSnapshot] {
    guard let data = try? Data(contentsOf: fileURL),
      let file = try? JSONDecoder().decode(CacheFile.self, from: data)
    else {
      return [:]
    }
    var snapshots: [ProviderID: ProviderSnapshot] = [:]
    for snapshot in file.snapshots {
      snapshots[snapshot.provider] = snapshot
    }
    return snapshots
  }

  func save(_ snapshots: [ProviderID: ProviderSnapshot]) {
    let directory = fileURL.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = CacheFile(snapshots: ProviderID.allCases.compactMap { snapshots[$0] })
    guard let data = try? JSONEncoder().encode(file) else { return }
    try? data.write(to: fileURL, options: .atomic)
  }

  private struct CacheFile: Codable {
    let snapshots: [ProviderSnapshot]
  }
}
