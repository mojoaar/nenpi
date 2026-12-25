package dev.mojoaar.nenpi.domain

import java.time.Instant
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit

enum class DeepSeekTier { PEAK, OFF_PEAK }

object DeepSeekRateSchedule {
  fun tier(at: Instant): DeepSeekTier {
    val time = at.atOffset(ZoneOffset.UTC)
    val day = time.dayOfWeek.value
    val hour = time.hour
    val peak = day in 1..5 && (hour in 1..3 || hour in 6..9)
    return if (peak) DeepSeekTier.PEAK else DeepSeekTier.OFF_PEAK
  }

  fun nextTransition(after: Instant): Instant {
    val startTier = tier(after)
    var candidate = after.truncatedTo(ChronoUnit.HOURS).plusSeconds(3600)
    repeat(24 * 8) {
      if (tier(candidate) != startTier) return candidate
      candidate = candidate.plusSeconds(3600)
    }
    return candidate
  }
}
