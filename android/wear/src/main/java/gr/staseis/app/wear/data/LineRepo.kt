package gr.staseis.app.wear.data

import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.LineLive
import gr.staseis.app.wear.core.LineLiveFormat
import gr.staseis.app.wear.core.Payload
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.URLEncoder

/**
 * A line's buses now, `GET {api}/v1/lines/{line}` (~1 KB): only while a line screen is visible. The server
 * says when its answer changes (`next_update_at`); the screen waits for that, at least 30 s. One request per
 * open line, never one per stop. An answer younger than 30 s is reused (back and forth between screens).
 */
object LineRepo {
    const val MIN_INTERVAL_S = 30L
    private val BACKOFF_S = longArrayOf(30, 60, 120)

    private data class Entry(val live: LineLive, val atS: Long)
    private val memory = HashMap<String, Entry>()

    /** The answer, or null on failure. */
    suspend fun get(city: City, line: String): LineLive? {
        if (!Payload.LINE_RE.matches(line)) return null
        val k = "${city.key}/$line"
        val now = ArrivalsRepo.nowS()
        synchronized(memory) { memory[k] }?.takeIf { now - it.atS in 0L until MIN_INTERVAL_S }?.let { return it.live }
        val live = withContext(Dispatchers.IO) {
            try {
                val body = Http.getString("${city.api}/v1/lines/${URLEncoder.encode(line, "UTF-8")}", LineLiveFormat.MAX_BODY)
                LineLiveFormat.decode(body)
            } catch (_: Exception) {
                null
            }
        } ?: return null
        synchronized(memory) { memory[k] = Entry(live, now) }
        return live
    }

    /** Seconds until the next request: the server's `next_update_at` (at least 30 s), or the back-off. */
    fun delayS(live: LineLive?, failures: Int, nowS: Long): Long = when {
        live == null -> BACKOFF_S[minOf(maxOf(failures - 1, 0), BACKOFF_S.size - 1)]
        else -> ((live.nextUpdateS ?: 0) - nowS).coerceIn(MIN_INTERVAL_S, 120)
    }
}
