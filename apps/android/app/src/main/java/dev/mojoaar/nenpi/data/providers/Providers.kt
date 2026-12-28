package dev.mojoaar.nenpi.data.providers

import dev.mojoaar.nenpi.data.network.ApiClient
import dev.mojoaar.nenpi.domain.MoatStatus
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.PrepaidBalanceBreakdown
import dev.mojoaar.nenpi.domain.ProviderCredential
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.SpendLimit
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import java.math.BigDecimal
import java.net.URLEncoder
import java.time.Instant
import java.time.OffsetDateTime

enum class ProviderErrorKind(val messageKey: String) {
  UNAUTHORIZED("error.unauthorized"),
  FORBIDDEN("error.forbidden"),
  NETWORK("error.network"),
  SERVER("error.server"),
  DECODE("error.decode"),
  MISSING_CREDENTIALS("error.missingCredentials"),
  UNKNOWN("error.unknown")
}

class ProviderException(val kind: ProviderErrorKind) : Exception(kind.name)

private val json = Json { ignoreUnknownKeys = true; isLenient = true }

private fun authHeaders(apiKey: String): Map<String, String> = mapOf("Authorization" to "Bearer $apiKey")

private fun parseObject(body: String): JsonObject {
  return try {
    json.parseToJsonElement(body).jsonObject
  } catch (_: Exception) {
    throw ProviderException(ProviderErrorKind.DECODE)
  }
}

private fun requestJson(client: ApiClient, url: String, headers: Map<String, String>): JsonObject {
  val response = try {
    client.get(url, headers)
  } catch (error: ProviderException) {
    throw error
  } catch (_: Exception) {
    throw ProviderException(ProviderErrorKind.NETWORK)
  }
  if (response.code !in 200..299) {
    throw ProviderException(
      when (response.code) {
        401 -> ProviderErrorKind.UNAUTHORIZED
        403 -> ProviderErrorKind.FORBIDDEN
        else -> ProviderErrorKind.SERVER
      }
    )
  }
  return parseObject(response.body)
}

private fun optionalJson(client: ApiClient, url: String, headers: Map<String, String>): JsonObject? {
  return try {
    val response = client.get(url, headers)
    if (response.code in 200..299) parseObject(response.body) else null
  } catch (_: Exception) {
    null
  }
}

private fun parseOptionalArray(body: String): JsonArray? {
  return try {
    json.parseToJsonElement(body) as? JsonArray
  } catch (_: Exception) {
    null
  }
}

private fun optionalArray(client: ApiClient, url: String, headers: Map<String, String>): JsonArray? {
  return try {
    val response = client.get(url, headers)
    if (response.code in 200..299) parseOptionalArray(response.body) else null
  } catch (_: Exception) {
    null
  }
}

private fun JsonObject.obj(key: String): JsonObject? = this[key] as? JsonObject
private fun JsonObject.arr(key: String): JsonArray? = this[key] as? JsonArray
private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun JsonObject.decimal(key: String): BigDecimal? = (this[key] as? JsonPrimitive)?.content?.trim()?.toBigDecimalOrNull()
private fun JsonObject.number(key: String): Double? = (this[key] as? JsonPrimitive)?.content?.trim()?.toDoubleOrNull()
private fun JsonObject.long(key: String): Long? = (this[key] as? JsonPrimitive)?.content?.trim()?.toLongOrNull()
private fun JsonObject.bool(key: String): Boolean? = (this[key] as? JsonPrimitive)?.content?.trim()?.toBooleanStrictOrNull()

private fun parseIsoInstant(value: String?): Instant? {
  if (value.isNullOrBlank()) return null
  return try {
    OffsetDateTime.parse(value).toInstant()
  } catch (_: Exception) {
    null
  }
}

private fun parseResetValue(primitive: JsonPrimitive?): Instant? {
  if (primitive == null) return null
  val raw = primitive.content.trim()
  if (raw.isEmpty()) return null
  if (primitive.isString) return parseIsoInstant(raw)
  val millis = raw.toLongOrNull() ?: return null
  if (millis <= 0) return null
  return Instant.ofEpochMilli(millis)
}

private fun epochMillis(value: Long?): Instant? = value?.takeIf { it > 0 }?.let { Instant.ofEpochMilli(it) }

private fun withOrg(base: String, path: String, orgID: String?): String {
  if (orgID.isNullOrBlank()) return "$base$path"
  val encoded = URLEncoder.encode(orgID, "UTF-8")
  return "$base$path?orgId=$encoded"
}

class DeepSeekProvider(private val client: ApiClient) {
  suspend fun fetch(credentials: ProviderCredential, now: Instant): ProviderSnapshot {
    val root = requestJson(client, "https://api.deepseek.com/user/balance", authHeaders(credentials.apiKey))
    val available = root.bool("is_available") ?: true
    val infos = root.arr("balance_infos") ?: throw ProviderException(ProviderErrorKind.DECODE)

    data class Entry(val order: Int, val window: UsageWindow, val breakdown: PrepaidBalanceBreakdown?)

    val entries = infos.mapNotNull { element ->
      val info = element as? JsonObject ?: return@mapNotNull null
      val currency = info.str("currency")?.trim()?.uppercase() ?: return@mapNotNull null
      val order = when (currency) {
        "USD" -> 0
        "CNY" -> 1
        else -> return@mapNotNull null
      }
      val amount = info.str("total_balance")?.trim()?.toBigDecimalOrNull() ?: return@mapNotNull null
      val id = if (order == 0) WindowId.BALANCE_USD else WindowId.BALANCE_CNY
      val window = UsageWindow(id, WindowValue.Credits(Money(amount, currency)))
      val granted = info.str("granted_balance")?.trim()?.toBigDecimalOrNull()
      val topped = info.str("topped_up_balance")?.trim()?.toBigDecimalOrNull()
      val breakdown = if (granted != null && topped != null && granted.signum() >= 0 && topped.signum() >= 0) {
        PrepaidBalanceBreakdown(Money(granted, currency), Money(topped, currency))
      } else null
      Entry(order, window, breakdown)
    }.sortedBy { it.order }

    if (entries.isEmpty()) throw ProviderException(ProviderErrorKind.DECODE)
    return ProviderSnapshot(
      provider = ProviderId.DEEP_SEEK,
      windows = entries.map { it.window },
      updatedAt = now,
      details = ProviderDetails(
        balanceUnavailable = !available,
        balanceBreakdowns = entries.mapNotNull { it.breakdown }
      )
    )
  }
}

class OpenCodeProvider(private val client: ApiClient) {
  suspend fun fetch(credentials: ProviderCredential, now: Instant): ProviderSnapshot = coroutineScope {
    val headers = mutableMapOf("Authorization" to "Bearer ${credentials.apiKey}")
    if (!credentials.orgID.isNullOrBlank()) headers["x-opencode-org-id"] = credentials.orgID!!

    val consoleDeferred = async(Dispatchers.IO) { fetchConsoleMetadata(headers) }
    val root = requestJson(client, "https://opencode.ai/inference/go/v1/usage", headers)
    val usage = root.obj("usage") ?: throw ProviderException(ProviderErrorKind.DECODE)
    val specs = listOf(
      WindowId.ROLLING to "rolling",
      WindowId.WEEKLY to "weekly",
      WindowId.MONTHLY to "monthly"
    )
    val windows = specs.mapNotNull { (id, key) ->
      if (!usage.containsKey(key)) return@mapNotNull null
      val node = usage[key] as? JsonObject ?: throw ProviderException(ProviderErrorKind.DECODE)
      var points = node.number("percent") ?: throw ProviderException(ProviderErrorKind.DECODE)
      val status = node.str("status")
      var limited = status == "rate-limited" || (status == null && node.bool("limited") == true)
      var resetAt = parseResetValue(node["resetsAt"] as? JsonPrimitive)
      if (resetAt != null && !resetAt.isAfter(now)) {
        points = 0.0
        limited = false
        resetAt = null
      }
      UsageWindow(id, WindowValue.Percent(points), resetAt = resetAt, isLimited = limited)
    }
    if (windows.isEmpty()) throw ProviderException(ProviderErrorKind.DECODE)

    val (accountName, spendLimits) = consoleDeferred.await()

    ProviderSnapshot(
      provider = ProviderId.OPEN_CODE_GO,
      accountName = accountName,
      windows = windows,
      updatedAt = now,
      details = if (spendLimits.isEmpty()) null else ProviderDetails(spendLimits = spendLimits)
    )
  }

  private fun fetchConsoleMetadata(headers: Map<String, String>): Pair<String?, List<SpendLimit>> {
    val me = optionalJson(client, "https://opencode.ai/console/api/v2/me", headers) ?: return null to emptyList()
    val workspaceName = me.obj("workspace")?.str("name")?.trim()?.takeIf { it.isNotEmpty() }
    val scopes = me.arr("scopes")?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }.orEmpty()
    val credential = me.obj("credential")
    val memberID = (credential?.obj("user")?.str("id") ?: credential?.obj("service_account")?.str("id"))
      ?.trim()
      ?.takeIf { it.isNotEmpty() }
    if ("budgets:read" !in scopes || memberID == null) return workspaceName to emptyList()

    val rows = optionalArray(client, "https://opencode.ai/console/api/v2/budgets/members", headers)
      ?: return workspaceName to emptyList()
    val limits = rows.mapNotNull { element ->
      val row = element as? JsonObject ?: return@mapNotNull null
      if (row.str("user_id")?.trim() != memberID) return@mapNotNull null
      val limit = microCentsToUsd(row.str("limit_micro_cents")) ?: return@mapNotNull null
      val spent = microCentsToUsd(row.str("spent_micro_cents")) ?: return@mapNotNull null
      SpendLimit(
        scope = "budget",
        modelLabel = null,
        limit = limit,
        spent = spent,
        isLimited = row.bool("exceeded") ?: false,
        resetAt = parseIsoInstant(row.str("resets_at")),
        resetInterval = null
      )
    }
    return workspaceName to limits
  }

  private fun microCentsToUsd(raw: String?): Money? {
    val value = raw?.trim()?.toBigDecimalOrNull() ?: return null
    return Money(value.divide(BigDecimal("100000000")), "USD")
  }
}

private data class PlanInfo(val name: String, val pool: BigDecimal?)

private val planTable = mapOf(
  "go" to PlanInfo("Go", BigDecimal("10")),
  "gov1" to PlanInfo("Go", BigDecimal("10")),
  "goat" to PlanInfo("GOAT", BigDecimal("100")),
  "pro" to PlanInfo("Pro", BigDecimal("110")),
  "prov1" to PlanInfo("Pro", BigDecimal("80")),
  "provider" to PlanInfo("Provider", BigDecimal("15")),
  "max" to PlanInfo("Max 10x", BigDecimal("150")),
  "max10x" to PlanInfo("Max 10x", BigDecimal("150")),
  "ultra" to PlanInfo("Max 20x", BigDecimal("300")),
  "max20x" to PlanInfo("Max 20x", BigDecimal("300")),
  "teamspro" to PlanInfo("Team Pro", BigDecimal("40"))
)

private fun normalizedPlanKey(raw: String?): String? {
  var value = raw?.trim()?.lowercase() ?: return null
  value = when {
    value.startsWith("individual-") -> value.removePrefix("individual-")
    value.startsWith("personal-") -> value.removePrefix("personal-")
    else -> value
  }
  return value.filter { it in 'a'..'z' || it in '0'..'9' }.takeIf { it.isNotEmpty() }
}

class CommandCodeProvider(private val client: ApiClient) {
  suspend fun fetch(credentials: ProviderCredential, now: Instant): ProviderSnapshot = coroutineScope {
    val headers = authHeaders(credentials.apiKey)
    val base = "https://api.commandcode.ai"

    val whoami = optionalJson(client, "$base/v1/whoami?limits=1", headers)
    val user = whoami?.obj("user")
    val accountName = (user?.str("userName") ?: user?.str("email"))?.trim()?.takeIf { it.isNotEmpty() }
    val orgID = credentials.orgID ?: whoami?.obj("org")?.str("id")?.trim()?.takeIf { it.isNotEmpty() }

    val spendLimits = whoami?.arr("orgLimits")?.mapNotNull { element ->
      val obj = element as? JsonObject ?: return@mapNotNull null
      val limit = obj.decimal("limit") ?: return@mapNotNull null
      val spent = obj.decimal("spent") ?: BigDecimal.ZERO
      SpendLimit(
        scope = obj.str("scope"),
        modelLabel = obj.str("modelLabel"),
        limit = Money(limit, "USD"),
        spent = Money(spent, "USD"),
        isLimited = obj.bool("exceeded") ?: false,
        resetAt = parseIsoInstant(obj.str("resetAt")),
        resetInterval = obj.str("resetInterval")
      )
    } ?: emptyList()

    val creditsDeferred = async(Dispatchers.IO) {
      requestJson(client, withOrg(base, "/v1/billing/credits", orgID), headers)
    }
    val summaryDeferred = async(Dispatchers.IO) {
      optionalJson(client, withOrg(base, "/v1/usage/summary", orgID), headers)
    }
    val subscriptionsDeferred = async(Dispatchers.IO) {
      optionalJson(client, withOrg(base, "/v1/billing/subscriptions", orgID), headers)
    }

    val creditsRoot = creditsDeferred.await()
    val credits = creditsRoot.obj("credits") ?: throw ProviderException(ProviderErrorKind.DECODE)
    val limits = creditsRoot.obj("windowLimits") ?: throw ProviderException(ProviderErrorKind.DECODE)

    val fiveHour = moneyWindow(WindowId.FIVE_HOUR, limits.obj("fiveHour"), now)
    val weekly = moneyWindow(WindowId.WEEKLY, limits.obj("weekly"), now)

    val moat = (creditsRoot.obj("moat") ?: credits.obj("moat"))?.let { node ->
      MoatStatus(
        interval = node.str("interval"),
        currentPeriodEnd = epochMillis(node.long("currentPeriodEnd")),
        cancelAtPeriodEnd = node.bool("cancelAtPeriodEnd") ?: false,
        savings = node.decimal("savingsTotalUsd")?.let { Money(it, "USD") }
      )
    }

    val summary = summaryDeferred.await()
    val summaryUsed = summary?.decimal("totalMonthlyCredits")

    val subscriptions = subscriptionsDeferred.await()
    val subData = subscriptions?.takeIf { it.bool("success") != false }?.obj("data")
    val rawPlan = subData?.str("planId") ?: credits.str("planId")
    val plan = normalizedPlanKey(rawPlan)?.let { planTable[it] }
    val planName = plan?.name ?: rawPlan?.trim()?.takeIf { it.isNotEmpty() }
    val subscriptionCredits = subData?.decimal("monthlyCredits")
    val subscriptionEnd = parseIsoInstant(subData?.str("currentPeriodEnd"))

    val monthlyRemaining = credits.decimal("monthlyCredits")
    val monthly = monthlyRemaining?.let { remaining ->
      val resetAt = subscriptionEnd ?: moat?.currentPeriodEnd
      val cap = subscriptionCredits ?: summaryUsed?.let { it + remaining } ?: plan?.pool
      if (cap != null) {
        val used = if (subscriptionCredits == null && summaryUsed != null) {
          summaryUsed
        } else {
          (cap - remaining).max(BigDecimal.ZERO)
        }
        UsageWindow(
          id = WindowId.MONTHLY,
          value = WindowValue.MoneyAmount(used, cap, remaining),
          resetAt = resetAt,
          isLimited = false
        )
      } else {
        UsageWindow(
          id = WindowId.MONTHLY,
          value = WindowValue.Credits(Money(remaining, "USD")),
          resetAt = resetAt,
          isLimited = false
        )
      }
    }

    val windows = listOfNotNull(fiveHour, weekly, monthly)
    if (windows.isEmpty()) throw ProviderException(ProviderErrorKind.DECODE)

    val details = ProviderDetails(
      purchasedCredits = credits.decimal("purchasedCredits")?.let { Money(it, "USD") },
      freeCredits = credits.decimal("freeCredits")?.let { Money(it, "USD") },
      belowThreshold = credits.bool("belowThreshold") ?: false,
      creditThreshold = credits.decimal("creditThreshold")?.let { Money(it, "USD") },
      moat = moat,
      spendLimits = spendLimits,
      accountOrgID = orgID,
      balanceUnavailable = false
    )

    return@coroutineScope ProviderSnapshot(
      provider = ProviderId.COMMAND_CODE,
      planName = planName,
      accountName = accountName,
      windows = windows,
      updatedAt = now,
      details = details
    )
  }

  private fun moneyWindow(id: WindowId, node: JsonObject?, now: Instant): UsageWindow? {
    if (node == null) return null
    val used = node.decimal("used") ?: return null
    val cap = node.decimal("cap") ?: return null
    val limited = node.bool("exceeded") ?: false
    val reset = epochMillis(node.long("resetAt"))
    if (reset != null && !reset.isAfter(now)) {
      return UsageWindow(
        id = id,
        value = WindowValue.MoneyAmount(BigDecimal.ZERO, cap, cap),
        resetAt = null,
        isLimited = false
      )
    }
    return UsageWindow(
      id = id,
      value = WindowValue.MoneyAmount(used, cap, (cap - used).max(BigDecimal.ZERO)),
      resetAt = reset,
      isLimited = limited
    )
  }
}
