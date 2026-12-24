import NenpiCore
import SwiftUI

@MainActor
struct SettingsView: View {
  let model: AppModel
  var onLanguageChange: (() -> Void)?
  private let form: SettingsFormState
  @ObservedObject private var launchAtLogin: LaunchAtLoginController
  @ObservedObject private var notifications: NotificationController

  init(model: AppModel, onLanguageChange: (() -> Void)? = nil) {
    self.init(
      model: model,
      onLanguageChange: onLanguageChange,
      form: SettingsFormState(),
      launchAtLogin: LaunchAtLoginController(
        service: SystemLaunchAtLoginService(),
        isInstalledInApplications: LaunchAtLoginController.isBundleInApplications()
      ),
      notifications: NotificationController(model: model)
    )
  }

  init(
    model: AppModel,
    onLanguageChange: (() -> Void)?,
    form: SettingsFormState,
    launchAtLogin: LaunchAtLoginController,
    notifications: NotificationController
  ) {
    self.model = model
    self.onLanguageChange = onLanguageChange
    self.form = form
    self._launchAtLogin = ObservedObject(wrappedValue: launchAtLogin)
    self._notifications = ObservedObject(wrappedValue: notifications)
  }

  var body: some View {
    let loc = model.localization
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 8) {
        Text(loc.t("settings.providers"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.secondary)
        ForEach(ProviderID.allCases, id: \.self) { provider in
          providerCard(provider, loc: loc)
        }
      }
      VStack(alignment: .leading, spacing: 8) {
        Text(loc.t("settings.general"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.secondary)
        generalCard(loc: loc)
      }
      VStack(alignment: .leading, spacing: 8) {
        Text(loc.t("settings.about"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.secondary)
        aboutCard(loc: loc)
      }
    }
    .padding(20)
    .frame(width: 420, alignment: .leading)
    .fixedSize(horizontal: false, vertical: true)
    .background(Color(nsColor: .windowBackgroundColor))
    .onChange(of: model.language) { _, _ in onLanguageChange?() }
  }

  private func providerCard(_ provider: ProviderID, loc: Localization) -> some View {
    let source = model.credentialSource(for: provider)
    let hasDraft = !form.draft(provider).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let savedOrganizationID = model.organizationID(for: provider)
    let organizationDraft = form.organizationDraft(provider, saved: savedOrganizationID)
    let hasOrganizationChanges = organizationDraft.trimmingCharacters(in: .whitespacesAndNewlines)
      != (savedOrganizationID ?? "")
    return VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Toggle(loc.t(provider.nameKey), isOn: Binding(
          get: { model.enabledProviders.contains(provider) },
          set: { model.setEnabled(provider, $0) }
        ))
        .toggleStyle(.switch)
        .font(.system(size: 13, weight: .semibold))
        Spacer(minLength: 8)
        Text(loc.t(sourceKey(source)))
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(loc.t("settings.apiKey"))
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
        HStack(spacing: 8) {
          SecureField(loc.t(hintKey(provider)), text: Binding(
            get: { form.draft(provider) },
            set: { form.setDraft($0, for: provider) }
          ))
          .textFieldStyle(.roundedBorder)
          .accessibilityLabel(loc.t(hintKey(provider)))
          Button(loc.t("action.save")) { form.save(provider, using: model) }
            .disabled(!hasDraft)
          if source == .keychain {
            Button(loc.t("action.remove")) { form.remove(provider, using: model) }
              .buttonStyle(.borderless)
              .foregroundStyle(.red)
          }
        }
      }
      if provider == .openCodeGo {
        VStack(alignment: .leading, spacing: 4) {
          Text(loc.t("settings.organizationID"))
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
          HStack(spacing: 8) {
            TextField(loc.t("settings.organizationID"), text: Binding(
              get: { form.organizationDraft(provider, saved: model.organizationID(for: provider)) },
              set: { form.setOrganizationDraft($0, for: provider) }
            ))
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel(loc.t("settings.organizationID"))
            Button(loc.t("action.save")) { form.saveOrganizationID(provider, using: model) }
              .disabled(!hasOrganizationChanges)
          }
        }
        HStack {
          Text(loc.t("settings.openCodePlan"))
          Spacer()
          Picker(loc.t("settings.openCodePlan"), selection: Binding(
            get: { model.openCodePlan },
            set: { model.setOpenCodePlan($0) }
          )) {
            ForEach(OpenCodePlan.allCases, id: \.self) { plan in
              Text(loc.t(plan.labelKey)).tag(plan)
            }
          }
          .labelsHidden()
          .frame(width: 140)
          .accessibilityLabel(loc.t("settings.openCodePlan"))
        }
      }
      if form.saveFailures.contains(provider) || form.organizationSaveFailures.contains(provider) {
        Label(loc.t("settings.keychainError"), systemImage: "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(.red)
      }
    }
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
    )
  }

  private func generalCard(loc: Localization) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(loc.t("settings.displayStyle"))
        Spacer()
        Picker(loc.t("settings.displayStyle"), selection: Binding(
          get: { model.displayStyle },
          set: { model.setDisplayStyle($0) }
        )) {
          ForEach(DisplayStyle.allCases, id: \.self) { style in
            Text(loc.t(style.labelKey)).tag(style)
          }
        }
        .labelsHidden()
        .frame(width: 160)
        .accessibilityLabel(loc.t("settings.displayStyle"))
      }
      Divider()
      HStack {
        Text(loc.t("settings.language"))
        Spacer()
        Picker(loc.t("settings.language"), selection: Binding(
          get: { model.language },
          set: { model.setLanguage($0) }
        )) {
          ForEach(AppLanguage.allCases, id: \.self) { language in
            Text(loc.t("language.\(language.rawValue)")).tag(language)
          }
        }
        .labelsHidden()
        .frame(width: 160)
        .accessibilityLabel(loc.t("settings.language"))
      }
      Divider()
      HStack {
        Text(loc.t("settings.showCommandCodeDollars"))
        Spacer()
        Toggle(loc.t("settings.showCommandCodeDollars"), isOn: Binding(
          get: { model.showCommandCodeDollars },
          set: { model.setShowCommandCodeDollars($0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(loc.t("settings.showCommandCodeDollars"))
      }
      Divider()
      HStack {
        Text(loc.t("settings.showExtraCredits"))
        Spacer()
        Toggle(loc.t("settings.showExtraCredits"), isOn: Binding(
          get: { model.showExtraCredits },
          set: { model.setShowExtraCredits($0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(loc.t("settings.showExtraCredits"))
      }
      Divider()
      HStack {
        Text(loc.t("settings.showCountdownForecast"))
        Spacer()
        Toggle(loc.t("settings.showCountdownForecast"), isOn: Binding(
          get: { model.showCountdownForecast },
          set: { model.setShowCountdownForecast($0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(loc.t("settings.showCountdownForecast"))
      }
      Divider()
      HStack {
        Text(loc.t("settings.limitNotifications"))
        Spacer()
        Toggle(loc.t("settings.limitNotifications"), isOn: Binding(
          get: { notifications.isEnabled },
          set: { notifications.setEnabled($0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(loc.t("settings.limitNotifications"))
      }
      if let noticeKey = notifications.noticeKey {
        Label(loc.t(noticeKey), systemImage: "info.circle")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Button(loc.t("action.openSystemSettings")) {
          notifications.openSystemSettings()
        }
        .buttonStyle(.link)
        .font(.caption)
      }
      Divider()
      HStack {
        Text(loc.t("settings.launchAtLogin"))
        Spacer()
        Toggle(loc.t("settings.launchAtLogin"), isOn: Binding(
          get: { launchAtLogin.isEnabled },
          set: { launchAtLogin.set($0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel(loc.t("settings.launchAtLogin"))
      }
      if let noticeKey = launchAtLogin.noticeKey {
        Label(loc.t(noticeKey), systemImage: "info.circle")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let errorKey = launchAtLogin.errorKey {
        Label(loc.t(errorKey), systemImage: "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
        if let detail = launchAtLogin.errorDetail {
          Text(detail)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
      }
    }
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
    )
  }

  private func aboutCard(loc: Localization) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Nenpi \(appVersion)")
        .font(.system(size: 13, weight: .semibold))
      Link(destination: URL(string: "https://johansen.foo")!) {
        Text(loc.t("settings.aboutAuthor"))
          .font(.caption)
      }
      .accessibilityLabel(loc.t("settings.aboutAuthor"))
      Link(destination: URL(string: "https://github.com/mojoaar/nenpi")!) {
        Text(loc.t("settings.aboutSource"))
          .font(.caption)
      }
      .accessibilityLabel(loc.t("settings.aboutSource"))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
    )
  }

  private var appVersion: String {
    AppVersion.display(
      shortVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    )
  }

  private func sourceKey(_ source: CredentialSource?) -> String {
    switch source {
    case .some(.keychain): return "credentials.source.keychain"
    case .some(.environment): return "credentials.source.environment"
    case .some(.authFile): return "credentials.source.authFile"
    case .none: return "credentials.source.missing"
    }
  }

  private func hintKey(_ provider: ProviderID) -> String {
    switch provider {
    case .commandCode: return "settings.commandCodeOverride"
    case .openCodeGo: return "settings.openCodeKey"
    case .deepSeek: return "settings.deepSeekKey"
    }
  }
}
