import Foundation

struct OpenCodeConsoleMe: Decodable {
  let workspace: Workspace?
  let credential: Credential?
  let effectiveRole: String?
  let scopes: [String]?

  struct Workspace: Decodable {
    let id: String?
    let name: String?
  }

  struct Credential: Decodable {
    let kind: String?
    let user: User?
    let serviceAccount: ServiceAccount?

    private enum CodingKeys: String, CodingKey {
      case kind, user, serviceAccount = "service_account"
    }

    struct User: Decodable {
      let id: String?
      let email: String?
    }

    struct ServiceAccount: Decodable {
      let id: String?
      let name: String?
    }
  }

  var workspaceName: String? {
    let value = workspace?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
    return value?.isEmpty == false ? value : nil
  }

  var memberID: String? {
    let value = credential?.user?.id ?? credential?.serviceAccount?.id
    let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed?.isEmpty == false ? trimmed : nil
  }

  func hasScope(_ scope: String) -> Bool {
    scopes?.contains(scope) == true
  }
}

struct OpenCodeBudgetMember: Decodable {
  let userId: String?
  let limitMicroCents: String?
  let spentMicroCents: String?
  let exceeded: Bool?
  let resetsAt: String?

  private enum CodingKeys: String, CodingKey {
    case userId = "user_id"
    case limitMicroCents = "limit_micro_cents"
    case spentMicroCents = "spent_micro_cents"
    case exceeded
    case resetsAt = "resets_at"
  }
}
