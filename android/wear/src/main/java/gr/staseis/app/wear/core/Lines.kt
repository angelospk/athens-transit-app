package gr.staseis.app.wear.core

import org.json.JSONArray
import org.json.JSONObject

/** One route of a line (trips.json `l[line][variant]`): its stops in order, as stop ids. */
data class LineVariant(val line: String, val id: String, val headsign: String, val stops: List<String>)

/** One way a line runs («→ ΣΥΝΤΑΓΜΑ»): the variants that end at (or near) the same terminus. */
data class Direction(val to: String, val variants: List<String>, val stops: List<String>)

/**
 * A line's directions as on the phone and the web (`lib/core/directions.dart`, web `src/lib/directions.ts`):
 * variants grouped by their last stop, not by headsign (an alternative route has its own headsign). With more
 * than two ends, the end with the fewest variants joins the nearest end within 1 km, until two are left.
 * Pure, so it is unit-tested.
 */
object Directions {
    private const val JOIN_M = 1000.0
    private val INT_KEY = Regex("^(0|[1-9]\\d{0,8})$")

    /** The variants in the web's order (integer keys first, ascending, then the rest), so ties break alike. */
    fun jsOrder(variants: List<LineVariant>): List<LineVariant> {
        val (ints, rest) = variants.partition { INT_KEY.matches(it.id) }
        return ints.sortedBy { it.id.toLong() } + rest
    }

    /**
     * The directions of one line. [stop] resolves a stop id (for the terminus name and the 1 km join).
     * Each direction's [Direction.stops] is its longest variant, or, with [through], the longest that serves
     * that stop; a direction that never serves [through] is left out.
     */
    fun of(variants: List<LineVariant>, stop: (String) -> IndexStop?, through: String? = null): List<Direction> {
        val ordered = jsOrder(variants)
        val byId = ordered.associateBy { it.id }
        val groups = LinkedHashMap<String, MutableList<String>>() // last stop id -> variant ids
        for (v in ordered) {
            val last = v.stops.lastOrNull() ?: continue
            groups.getOrPut(last) { ArrayList() } += v.id
        }
        while (groups.size > 2) {
            val keys = groups.keys.toList()
            val bySize = keys.sortedWith(compareBy({ groups.getValue(it).size }, { keys.indexOf(it) }))
            var best: Triple<String, String, Double>? = null
            for (a in bySize) {
                val pa = stop(a) ?: continue
                for (b in groups.keys) {
                    if (b == a) continue
                    val pb = stop(b) ?: continue
                    val d = Nearest.haversineM(pa.lat, pa.lon, pb.lat, pb.lon)
                    if (d <= JOIN_M && (best == null || d < best.third)) best = Triple(a, b, d)
                }
                if (best != null) break
            }
            if (best == null) break
            groups.getValue(best.second) += groups.remove(best.first)!!
        }
        val all = groups.map { (last, ids) ->
            val name = stop(last)?.name?.ifEmpty { null } ?: last
            Triple(name, ids, byId.getValue(ids.first()).headsign)
        }
        val out = ArrayList<Direction>()
        for ((name, ids, headsign) in all) {
            val pool = ids.map { byId.getValue(it) }.filter { through == null || through in it.stops }
            if (pool.isEmpty()) continue
            // The longest variant; the first on a tie (web order).
            val main = pool.reduce { a, b -> if (b.stops.size > a.stops.size) b else a }
            // Loops in both directions can end at stops with the same name: tell them apart.
            val twin = headsign.isNotEmpty() && all.any { it.first == name && it.second !== ids }
            out += Direction(if (twin) "$name ($headsign)" else name, ids, main.stops)
        }
        return out
    }
}

/** A bus of a line now: the variant it runs and the stop it heads to (`GET {api}/v1/lines/{line}`). */
data class LineBus(val variant: String?, val nextStop: String?, val atTerminus: Boolean)

data class LineLive(val buses: List<LineBus>, val nextUpdateS: Long?)

object LineLiveFormat {
    const val MAX_BODY = 256 * 1024
    private const val MAX_BUSES = 200

    /** Decodes the per-line JSON; a malformed body gives null. Every field is optional. */
    fun decode(body: String?): LineLive? {
        if (body == null || body.length > MAX_BODY) return null
        return try {
            val root = JSONObject(body)
            val arr = root.opt("vehicles") as? JSONArray ?: return LineLive(emptyList(), null)
            val out = ArrayList<LineBus>()
            for (i in 0 until minOf(arr.length(), MAX_BUSES)) {
                val v = arr.opt(i) as? JSONObject ?: continue
                val variant = idOf(v.opt("variant"))
                val next = idOf(v.opt("next_stop_id"))
                out += LineBus(variant, next, v.opt("at_terminus") == true)
            }
            val next = (root.opt("next_update_at") as? Number)?.toLong()?.takeIf { it > 0 }
            LineLive(out, next)
        } catch (_: Exception) {
            null
        }
    }

    private fun idOf(x: Any?): String? = when (x) {
        is String -> x
        is Int, is Long -> x.toString()
        else -> null
    }?.takeIf { Payload.ID_RE.matches(it) }

    /**
     * How many buses of [dir] head to each of its stops. A bus with a variant counts only when the variant is
     * in the direction; one without counts when its next stop is on the direction. A bus of the direction
     * waiting at its terminus with no next stop on the list counts at the first stop.
     */
    fun busesAt(live: LineLive, dir: Direction): Map<String, Int> {
        val onDir = dir.stops.toHashSet()
        val variants = dir.variants.toHashSet()
        val out = HashMap<String, Int>()
        for (b in live.buses) {
            if (b.variant != null && b.variant !in variants) continue
            val stop = b.nextStop?.takeIf { it in onDir }
                ?: dir.stops.firstOrNull()?.takeIf { b.atTerminus && b.variant != null }
                ?: continue
            out[stop] = (out[stop] ?: 0) + 1
        }
        return out
    }
}
