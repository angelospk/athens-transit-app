package gr.staseis.app.wear.data

import android.content.Context
import gr.staseis.app.wear.core.Arrivals
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.Payload
import gr.staseis.app.wear.core.SingleFlight
import gr.staseis.app.wear.core.StopData
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File

/** The last answer for a stop and how the last attempt went. */
data class StopSnapshot(
    val data: StopData?,
    val fetchedAtS: Long?,
    val lastFailed: Boolean,
    val decodeFailed: Boolean,
)

/**
 * Arrivals per stop: one request in flight per stop, back-off 30 → 60 → 120 s after failures, the last
 * body cached in app-private files with its time so the tile, the complication and the offline state
 * can use it.
 */
object ArrivalsRepo {
    private val BACKOFF_S = longArrayOf(30, 60, 120)
    /** Cached arrivals are kept at most 1 hour (as on watchOS). */
    private const val CACHE_MAX_AGE_S = 3600L

    private class Backoff(var failures: Int = 0, var notBeforeS: Long = 0)

    private val lock = Any()
    private val flight = SingleFlight<String, StopSnapshot>(AppScope)
    private val backoff = HashMap<String, Backoff>()
    private val flows = HashMap<String, MutableStateFlow<StopSnapshot?>>()

    private fun key(city: City, id: String) = "${city.key}_$id"
    fun nowS() = System.currentTimeMillis() / 1000

    fun flow(city: City, id: String): StateFlow<StopSnapshot?> = mutableFlow(city, id)

    private fun mutableFlow(city: City, id: String): MutableStateFlow<StopSnapshot?> = synchronized(lock) {
        flows.getOrPut(key(city, id)) { MutableStateFlow(null) }
    }

    private fun cacheDir(ctx: Context) = File(ctx.applicationContext.filesDir, "arrivals").apply { mkdirs() }
    private fun cacheFile(ctx: Context, city: City, id: String) = File(cacheDir(ctx), "${key(city, id)}.json")

    /** Cached arrivals (no network). Safe to call from the tile / complication. */
    fun cached(ctx: Context, city: City, id: String): StopSnapshot? {
        if (!Payload.ID_RE.matches(id)) return null
        val state = mutableFlow(city, id)
        state.value?.let { snap ->
            val at = snap.fetchedAtS
            if (at == null || nowS() - at in 0L..CACHE_MAX_AGE_S) return snap
            if (!state.compareAndSet(snap, null)) return state.value
        }
        return try {
            val f = cacheFile(ctx, city, id)
            if (!f.exists()) return null
            val o = JSONObject(f.readText())
            val at = o.getLong("at")
            if (nowS() - at !in 0L..CACHE_MAX_AGE_S) {
                f.delete()
                return null
            }
            val data = Arrivals.decode(o.optString("body"), id, at)
            val snap = StopSnapshot(data, at, lastFailed = false, decodeFailed = data == null)
            state.compareAndSet(null, snap)
            state.value
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Fetches the stop unless a request is already in flight (then waits for it) or the back-off says
     * wait (then returns the cache). Never throws.
     */
    suspend fun refresh(ctx: Context, city: City, id: String): StopSnapshot? {
        if (!Payload.ID_RE.matches(id)) return null
        val k = key(city, id)
        val waiting = synchronized(lock) {
            val b = backoff[k]
            b != null && b.notBeforeS - nowS() in 1L..BACKOFF_S.last() && !flight.inFlight(k)
        }
        if (waiting) return cached(ctx, city, id)
        // The fetch runs in the app scope: a cancelled caller never leaves the others waiting.
        val app = ctx.applicationContext
        return flight.run(k) { fetch(app, city, id) }
    }

    private suspend fun fetch(ctx: Context, city: City, id: String): StopSnapshot = withContext(Dispatchers.IO) {
        val k = key(city, id)
        val prev = cached(ctx, city, id)
        val snap = try {
            val body = Http.getString("${city.api}/v1/stops/$id", Arrivals.MAX_BODY)
            val at = nowS()
            val data = Arrivals.decode(body, id, at)
            if (data != null) {
                writeCache(ctx, city, id, body, at)
                StopSnapshot(data, at, lastFailed = false, decodeFailed = false)
            } else {
                null // Keep the last good timestamp and rows, just like a transport failure.
            }
        } catch (_: Exception) {
            null
        }
        synchronized(lock) {
            if (snap != null && !snap.decodeFailed) {
                backoff.remove(k)
            } else {
                val b = backoff.getOrPut(k) { Backoff() }
                b.notBeforeS = nowS() + BACKOFF_S[minOf(b.failures, BACKOFF_S.size - 1)]
                b.failures++
            }
        }
        val result = snap ?: StopSnapshot(prev?.data, prev?.fetchedAtS, lastFailed = true, decodeFailed = false)
        mutableFlow(city, id).value = result
        result
    }

    private fun writeCache(ctx: Context, city: City, id: String, body: String, at: Long) {
        try {
            val f = cacheFile(ctx, city, id)
            val tmp = File(f.parentFile, f.name + ".tmp")
            tmp.writeText(JSONObject().put("at", at).put("body", body).toString())
            tmp.renameTo(f)
            val cutoff = System.currentTimeMillis() - CACHE_MAX_AGE_S * 1000
            cacheDir(ctx).listFiles()?.forEach { if (it.lastModified() < cutoff) it.delete() }
        } catch (_: Exception) {
        }
    }
}
