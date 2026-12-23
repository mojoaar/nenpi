import Foundation
import Observation

@MainActor @Observable
public final class SettingsFormState {
  public var drafts: [ProviderID: String] = [:]
  public var saveFailures: Set<ProviderID> = []
  public var organizationSaveFailures: Set<ProviderID> = []
  private var organizationDrafts: [ProviderID: String] = [:]

  public init() {}

  public func draft(_ provider: ProviderID) -> String {
    drafts[provider] ?? ""
  }

  public func setDraft(_ value: String, for provider: ProviderID) {
    drafts[provider] = value
  }

  public func save(_ provider: ProviderID, using model: AppModel) {
    let raw = draft(provider)
    guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    if model.saveKey(raw, for: provider) {
      drafts[provider] = ""
      saveFailures.remove(provider)
    } else {
      saveFailures.insert(provider)
    }
  }

  public func remove(_ provider: ProviderID, using model: AppModel) {
    model.removeKey(for: provider)
    drafts[provider] = ""
    saveFailures.remove(provider)
    organizationDrafts[provider] = nil
    organizationSaveFailures.remove(provider)
  }

  public func organizationDraft(_ provider: ProviderID, saved: String?) -> String {
    organizationDrafts[provider] ?? saved ?? ""
  }

  public func setOrganizationDraft(_ value: String, for provider: ProviderID) {
    organizationDrafts[provider] = value
  }

  public func saveOrganizationID(_ provider: ProviderID, using model: AppModel) {
    guard let draft = organizationDrafts[provider] else { return }
    if model.saveOrganizationID(draft, for: provider) {
      organizationDrafts[provider] = nil
      organizationSaveFailures.remove(provider)
    } else {
      organizationSaveFailures.insert(provider)
    }
  }
}
