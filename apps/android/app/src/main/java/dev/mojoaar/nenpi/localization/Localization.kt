package dev.mojoaar.nenpi.localization

import android.content.Context
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.util.Locale

class Localization(private val table: Map<String, String>, val languageCode: String) {
  fun t(key: String, vararg args: Any?): String {
    var value = table[key] ?: key
    args.forEachIndexed { index, arg ->
      value = value.replace("{$index}", arg?.toString() ?: "")
    }
    return value
  }

  companion object {
    val supported = listOf("en", "da", "de", "es", "fr", "it", "sv", "nb")
    private val json = Json { ignoreUnknownKeys = true }

    fun fromTable(table: Map<String, String>, languageCode: String): Localization =
      Localization(table, languageCode)

    fun resolveCode(language: String, preferred: List<Locale>): String {
      if (language in supported) return language
      for (locale in preferred) {
        val raw = locale.language.lowercase()
        val code = if (raw == "no" || raw == "nb") "nb" else raw
        if (code in supported) return code
      }
      return "en"
    }

    fun load(context: Context, languageSetting: String): Localization {
      val code = resolveCode(languageSetting, listOf(Locale.getDefault()))
      val table = readAssets(context, code) ?: readAssets(context, "en") ?: emptyMap()
      return Localization(table, code)
    }

    private fun readAssets(context: Context, code: String): Map<String, String>? {
      return try {
        val text = context.assets.open("$code.json").bufferedReader().use { it.readText() }
        json.parseToJsonElement(text).jsonObject.mapValues { it.value.jsonPrimitive.content }
      } catch (_: Exception) {
        null
      }
    }
  }
}
