import AppIntents
import Foundation
import NenpiCore
import SwiftUI
import WidgetKit

enum WidgetProviderOption: String, AppEnum {
  case automatic
  case commandCode
  case openCodeGo
  case deepSeek

  static var typeDisplayRepresentation: TypeDisplayRepresentation {
    TypeDisplayRepresentation(name: "Provider")
  }

  static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
    [
      .automatic: DisplayRepresentation(title: "Automatic"),
      .commandCode: DisplayRepresentation(title: "Command Code"),
      .openCodeGo: DisplayRepresentation(title: "OpenCode Go"),
      .deepSeek: DisplayRepresentation(title: "DeepSeek API")
    ]
  }

  var providerID: ProviderID? {
    switch self {
    case .automatic: return nil
    case .commandCode: return .commandCode
    case .openCodeGo: return .openCodeGo
    case .deepSeek: return .deepSeek
    }
  }
}

struct WidgetProviderIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource { "Provider" }
  static var description: IntentDescription { "Choose a provider for this widget." }

  @Parameter(title: "Provider", default: .automatic)
  var provider: WidgetProviderOption
}

struct WidgetEntry: TimelineEntry {
  let date: Date
  let cards: [ProviderCardState]
  let settings: WidgetSharedSettings
  let localization: Localization
  let forecasts: [ProviderID: [WindowID: UsageForecast]]
  let selection: ProviderID?

  func at(_ date: Date) -> WidgetEntry {
    WidgetEntry(
      date: date,
      cards: cards,
      settings: settings,
      localization: localization,
      forecasts: forecasts,
      selection: selection
    )
  }
}

func widgetLocalization(for settings: WidgetSharedSettings) -> Localization {
  let directory = (Bundle.main.resourceURL ?? Bundle.main.bundleURL)
    .appendingPathComponent("locales", isDirectory: true)
  do {
    return try Localization.load(
      language: settings.languageSetting,
      preferred: Locale.preferredLanguages,
      directory: directory
    )
  } catch {
    return Localization(table: [:], languageCode: "en")
  }
}

enum WidgetSampleData {
  static func entry(
    date: Date,
    selection: ProviderID? = nil,
    settings: WidgetSharedSettings = WidgetSharedSettings(),
    localization: Localization? = nil
  ) -> WidgetEntry {
    let localization = localization ?? widgetLocalization(for: settings)
    let dollars: (String) -> Money = { raw in
      Money(amount: Decimal(string: raw) ?? 0, currency: "USD")
    }
    let resetShort = date.addingTimeInterval(2 * 3600)
    let resetDay = date.addingTimeInterval(6 * 86400)

    let commandCode = ProviderSnapshot(
      provider: .commandCode,
      planName: "Pro",
      accountName: nil,
      windows: [
        UsageWindow(
          id: .rolling,
          value: .money(used: dollars("18.00"), cap: dollars("70.00"), remaining: dollars("52.00")),
          resetAt: resetShort,
          isLimited: false
        ),
        UsageWindow(id: .monthly, value: .percent(64), resetAt: resetDay, isLimited: false)
      ],
      updatedAt: date,
      details: ProviderDetails(
        purchasedCredits: dollars("10.00"),
        moat: MoatStatus(
          interval: "monthly",
          currentPeriodEnd: resetDay,
          cancelAtPeriodEnd: false,
          savings: dollars("5.00")
        )
      )
    )
    let openCode = ProviderSnapshot(
      provider: .openCodeGo,
      planName: "Go",
      accountName: nil,
      windows: [
        UsageWindow(id: .fiveHour, value: .percent(33), resetAt: resetShort, isLimited: false),
        UsageWindow(id: .weekly, value: .percent(58), resetAt: resetDay, isLimited: false),
        UsageWindow(id: .monthly, value: .percent(12), resetAt: resetDay, isLimited: false)
      ],
      updatedAt: date
    )
    let deepSeek = ProviderSnapshot(
      provider: .deepSeek,
      planName: nil,
      accountName: nil,
      windows: [
        UsageWindow(id: .balanceUSD, value: .remainingCredits(dollars("12.50")), resetAt: nil, isLimited: false)
      ],
      updatedAt: date,
      details: ProviderDetails(
        balanceBreakdowns: [
          PrepaidBalanceBreakdown(granted: dollars("2.50"), toppedUp: dollars("10.00"))
        ]
      )
    )

    return WidgetEntry(
      date: date,
      cards: [
        ProviderCardState(provider: .commandCode, snapshot: commandCode, state: .ok),
        ProviderCardState(provider: .openCodeGo, snapshot: openCode, state: .ok),
        ProviderCardState(provider: .deepSeek, snapshot: deepSeek, state: .ok)
      ],
      settings: settings,
      localization: localization,
      forecasts: [:],
      selection: selection
    )
  }
}

@MainActor
func loadWidgetEntry(date: Date, selection: ProviderID?) async -> WidgetEntry {
  let settings = WidgetSharedSettings.load()
  let localization = widgetLocalization(for: settings)
  let store = WidgetUsageFactory.makeStore(
    enabled: settings.enabledSet,
    cacheFileURL: WidgetCacheLocation.defaultFileURL(),
    now: { date }
  )
  let initialCards = store.cards
  await store.refreshAll()
  let cards = WidgetCachedSnapshotPreserver.preserve(
    previous: initialCards,
    current: store.cards
  ).filter { settings.enabledSet.contains($0.provider) }
  if cards != store.cards.filter({ settings.enabledSet.contains($0.provider) }),
    let cacheURL = WidgetCacheLocation.defaultFileURL()
  {
    let snapshots = Dictionary(
      uniqueKeysWithValues: cards.compactMap { card in card.snapshot.map { (card.provider, $0) } }
    )
    WidgetCacheLocation.save(snapshots: snapshots, to: cacheURL)
  }
  var forecasts: [ProviderID: [WindowID: UsageForecast]] = [:]
  for card in cards {
    forecasts[card.provider] = store.forecast(for: card.provider)
  }
  return WidgetEntry(
    date: date,
    cards: cards,
    settings: settings,
    localization: localization,
    forecasts: forecasts,
    selection: selection
  )
}

func widgetTimeline(from base: WidgetEntry) -> Timeline<WidgetEntry> {
  var entries = [base]
  if base.settings.enabledSet.contains(.deepSeek) {
    let horizon = base.date.addingTimeInterval(24 * 3600)
    var cursor = base.date
    for _ in 0..<3 {
      guard let next = DeepSeekRateSchedule.nextTransition(after: cursor), next < horizon else { break }
      entries.append(base.at(next))
      cursor = next
    }
  }
  return Timeline(entries: entries, policy: .after(base.date.addingTimeInterval(15 * 60)))
}

struct StaticWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> WidgetEntry {
    WidgetSampleData.entry(date: Date())
  }

  func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
    let date = Date()
    if context.isPreview {
      completion(WidgetSampleData.entry(date: date))
      return
    }
    Task {
      completion(await loadWidgetEntry(date: date, selection: nil))
    }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
    let date = Date()
    Task {
      let entry = await loadWidgetEntry(date: date, selection: nil)
      completion(widgetTimeline(from: entry))
    }
  }
}

struct IntentWidgetProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> WidgetEntry {
    WidgetSampleData.entry(date: Date())
  }

  func snapshot(for configuration: WidgetProviderIntent, in context: Context) async -> WidgetEntry {
    let date = Date()
    let selection = configuration.provider.providerID
    if context.isPreview {
      return WidgetSampleData.entry(date: date, selection: selection)
    }
    return await loadWidgetEntry(date: date, selection: selection)
  }

  func timeline(for configuration: WidgetProviderIntent, in context: Context) async -> Timeline<WidgetEntry> {
    let date = Date()
    let selection = configuration.provider.providerID
    let entry = await loadWidgetEntry(date: date, selection: selection)
    return widgetTimeline(from: entry)
  }
}

struct NenpiCardsWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NenpiCards", provider: StaticWidgetProvider()) { entry in
      WidgetStyleEntryView(entry: entry, style: .cards, selection: nil)
        .containerBackground(for: .widget) { WidgetBrandBackground() }
    }
    .configurationDisplayName("Nenpi Cards")
    .description("All enabled providers in the Cards style.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

struct NenpiDenseWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NenpiDense", provider: StaticWidgetProvider()) { entry in
      WidgetStyleEntryView(entry: entry, style: .dense, selection: nil)
        .containerBackground(for: .widget) { WidgetBrandBackground() }
    }
    .configurationDisplayName("Nenpi Dense")
    .description("All enabled providers in the Dense style.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

struct NenpiFocusWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "NenpiFocus",
      intent: WidgetProviderIntent.self,
      provider: IntentWidgetProvider()
    ) { entry in
      WidgetStyleEntryView(entry: entry, style: .focus, selection: entry.selection)
        .containerBackground(for: .widget) { WidgetBrandBackground() }
    }
    .configurationDisplayName("Nenpi Focus")
    .description("One provider in Focus, or all enabled providers at larger sizes.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

struct NenpiRingsWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "NenpiRings",
      intent: WidgetProviderIntent.self,
      provider: IntentWidgetProvider()
    ) { entry in
      WidgetStyleEntryView(entry: entry, style: .rings, selection: entry.selection)
        .containerBackground(for: .widget) { WidgetBrandBackground() }
    }
    .configurationDisplayName("Nenpi Rings")
    .description("One provider in Rings, or all enabled providers at larger sizes.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

@main
struct NenpiWidgetBundle: WidgetBundle {
  var body: some Widget {
    NenpiCardsWidget()
    NenpiFocusWidget()
    NenpiRingsWidget()
    NenpiDenseWidget()
  }
}
