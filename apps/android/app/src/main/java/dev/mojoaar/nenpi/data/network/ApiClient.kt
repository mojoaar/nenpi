package dev.mojoaar.nenpi.data.network

import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

data class ApiResponse(val code: Int, val body: String)

interface ApiClient {
  fun get(url: String, headers: Map<String, String> = emptyMap()): ApiResponse
}

class OkHttpApiClient(
  private val client: OkHttpClient = OkHttpClient.Builder()
    .connectTimeout(15, TimeUnit.SECONDS)
    .readTimeout(15, TimeUnit.SECONDS)
    .callTimeout(15, TimeUnit.SECONDS)
    .build()
) : ApiClient {
  override fun get(url: String, headers: Map<String, String>): ApiResponse {
    val builder = Request.Builder().url(url)
    for ((key, value) in headers) builder.header(key, value)
    client.newCall(builder.get().build()).execute().use { response ->
      return ApiResponse(response.code, response.body?.string() ?: "")
    }
  }
}
