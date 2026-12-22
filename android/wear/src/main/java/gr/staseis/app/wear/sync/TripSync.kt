package gr.staseis.app.wear.sync

import android.content.Context
import androidx.core.content.edit
import androidx.core.net.toUri
import com.google.android.gms.wearable.DataItem
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.tasks.await
import org.json.JSONObject

data class TripLeg(
    val mode: String,
    val line: String?,
    val from: String?,
    val to: String?,
    val departAt: Long?,
    val arriveAt: Long?,
)

data class TripPoint(val lat: Double, val lon: Double)

data class ActiveTrip(
    val city: String,
    val active: Boolean,
    val legs: List<TripLeg>,
    val polyline: List<TripPoint>,
    val vehicle: String?,
    val progress: Double?,
    val now: Long?,
    val estimated: Boolean,
    val offline: Boolean,
) {
    val isCleared: Boolean get() = !active || legs.isEmpty()
    val currentLeg: TripLeg? get() {
        if (legs.isEmpty()) return null
        val p = progress ?: 0.0
        val idx = (p * legs.size).toInt().coerceIn(0, legs.lastIndex)
        return legs[idx]
    }
}

/** Offline active-trip cache. The JSON includes legs, timestamps and a simplified polyline. */
object TripSync {
    const val PATH = "/staseis/trip"
    const val KEY = "json"
    const val MAX_BYTES = 16_000
    const val MAX_POLYLINE = 250
    private const val PREFS = "active_trip"
    private const val VALUE = "payload"

    private val state = MutableStateFlow<ActiveTrip?>(null)
    @Volatile private var loaded = false

    fun flow(ctx: Context): StateFlow<ActiveTrip?> {
        current(ctx)
        return state
    }

    fun current(ctx: Context): ActiveTrip? {
        if (!loaded) synchronized(this) {
            if (!loaded) {
                state.value = payload(ctx)?.let(::parse)?.takeUnless { it.isCleared }
                loaded = true
            }
        }
        return state.value
    }

    fun reload(ctx: Context): ActiveTrip? {
        val next = payload(ctx)?.let(::parse)?.takeUnless { it.isCleared }
        synchronized(this) {
            state.value = next
            loaded = true
        }
        return next
    }

    fun apply(ctx: Context, item: DataItem): Boolean {
        if (item.uri.path != PATH) return false
        val json = try {
            DataMapItem.fromDataItem(item).dataMap.getString(KEY)
        } catch (_: Exception) {
            null
        } ?: return false
        return accept(ctx, json)
    }

    fun accept(ctx: Context, json: String?): Boolean {
        val trip = parse(json) ?: return false
        val prefs = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (trip.isCleared) {
            prefs.edit { remove(VALUE) }
            synchronized(this) {
                state.value = null
                loaded = true
            }
            return true
        }
        prefs.edit { putString(VALUE, json) }
        synchronized(this) {
            state.value = trip
            loaded = true
        }
        return true
    }

    fun parse(json: String?): ActiveTrip? {
        if (json.isNullOrBlank()) return null
        if (json.toByteArray(Charsets.UTF_8).size > MAX_BYTES) return null
        return try {
            val root = JSONObject(json)
            if (root.optInt("v") != 1 || root.optString("type") != "activeTrip") return null
            val polyArr = root.optJSONArray("polyline")
            if (polyArr != null && polyArr.length() > MAX_POLYLINE) return null
            val poly = buildList {
                if (polyArr != null) {
                    for (i in 0 until polyArr.length()) {
                        val pt = polyArr.optJSONArray(i) ?: return null
                        if (pt.length() != 2) return null
                        val lat = pt.optDouble(0, Double.NaN)
                        val lon = pt.optDouble(1, Double.NaN)
                        if (!lat.isFinite() || !lon.isFinite()) return null
                        add(TripPoint(lat, lon))
                    }
                }
            }
            val legsArr = root.optJSONArray("legs")
            val legs = buildList {
                if (legsArr != null) {
                    for (i in 0 until legsArr.length()) {
                        val o = legsArr.optJSONObject(i) ?: continue
                        add(
                            TripLeg(
                                mode = o.optString("mode", "ride"),
                                line = o.optString("line", "").ifEmpty { null },
                                from = o.optString("from", "").ifEmpty { null },
                                to = o.optString("to", "").ifEmpty { null },
                                departAt = if (o.has("departAt") && !o.isNull("departAt")) o.optLong("departAt") else null,
                                arriveAt = if (o.has("arriveAt") && !o.isNull("arriveAt")) o.optLong("arriveAt") else null,
                            ),
                        )
                    }
                }
            }
            val progress = if (root.has("progress") && !root.isNull("progress")) {
                root.optDouble("progress", Double.NaN).takeIf { it.isFinite() }?.coerceIn(0.0, 1.0)
            } else {
                null
            }
            val now = if (root.has("now") && !root.isNull("now")) root.optLong("now") else null
            ActiveTrip(
                city = root.optString("city", ""),
                active = root.optBoolean("active", true),
                legs = legs,
                polyline = poly,
                vehicle = root.optString("vehicle", "").ifEmpty { null },
                progress = progress,
                now = now,
                estimated = root.optBoolean("estimated", false),
                offline = root.optBoolean("offline", false),
            )
        } catch (_: Exception) {
            null
        }
    }

    /** Reads the current trip item at app start (the listener may have missed changes). */
    suspend fun pull(ctx: Context) {
        try {
            val buffer = Wearable.getDataClient(ctx.applicationContext).getDataItems("wear://*$PATH".toUri()).await()
            try {
                buffer.forEach { apply(ctx, it) }
            } finally {
                buffer.release()
            }
        } catch (_: Exception) {
            // No Play services / no phone: keep what we have.
        }
    }

    fun payload(ctx: Context): String? =
        ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(VALUE, null)
}
