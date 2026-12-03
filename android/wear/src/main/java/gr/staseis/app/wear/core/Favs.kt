package gr.staseis.app.wear.core

import org.json.JSONArray
import org.json.JSONObject

/** A favourite as shown: [fromPhone] ones are managed on the phone and cannot be removed on the watch. */
data class FavEntry(val fav: Fav, val fromPhone: Boolean)

/**
 * The merge rule (docs/WATCH.md): the phone's favourites for the city first, in the phone's order and with
 * its line filter; then the favourites added on the watch that the phone does not have. A phone favourite
 * cannot be removed on the watch. When the phone sends a stop that was added on the watch, the phone's
 * entry takes over (and the watch's copy is dropped, see [prune]). Pure, so it is unit-tested.
 */
object FavMerge {
    /** At most this many favourites added on the watch, per city. */
    const val MAX_WATCH = 20

    fun merge(phone: FavsPayload?, watch: List<Fav>, city: City): List<FavEntry> {
        val fromPhone = phone?.takeIf { it.city == city }?.favs.orEmpty()
        val ids = fromPhone.mapTo(HashSet()) { it.id }
        return fromPhone.map { FavEntry(it, true) } + watch.filter { it.id !in ids }.map { FavEntry(it, false) }
    }

    /** Adds [f] at the end (no duplicate, at most [MAX_WATCH]); unchanged when full or already there. */
    fun add(watch: List<Fav>, f: Fav): List<Fav> =
        if (watch.any { it.id == f.id } || watch.size >= MAX_WATCH) watch else watch + f

    fun remove(watch: List<Fav>, id: String): List<Fav> = watch.filterNot { it.id == id }

    /** Drops the watch's copies of stops the phone now sends for that city. */
    fun prune(watch: Map<City, List<Fav>>, phone: FavsPayload): Map<City, List<Fav>> {
        val ids = phone.favs.mapTo(HashSet()) { it.id }
        return watch.mapValues { (c, list) -> if (c == phone.city) list.filter { it.id !in ids } else list }
    }
}

/**
 * The watch's own favourites, per city, in app-private storage: `{"v":1,"cities":{"athens":[{id,name}]}}`.
 * Written only by the watch, but still validated on read (same rules as the phone payload).
 */
object WatchFavsFormat {
    fun encode(m: Map<City, List<Fav>>): String = JSONObject().apply {
        put("v", 1)
        put("cities", JSONObject().apply {
            m.forEach { (c, list) ->
                if (list.isNotEmpty()) put(c.key, JSONArray().apply {
                    list.forEach { f -> put(JSONObject().put("id", f.id).put("name", f.name)) }
                })
            }
        })
    }.toString()

    fun decode(json: String?): Map<City, List<Fav>> {
        if (json == null) return emptyMap()
        return try {
            val o = JSONObject(json)
            if (o.opt("v") != 1) return emptyMap()
            val cities = o.optJSONObject("cities") ?: return emptyMap()
            val out = LinkedHashMap<City, List<Fav>>()
            for (c in City.entries) {
                val arr = cities.optJSONArray(c.key) ?: continue
                val list = ArrayList<Fav>()
                for (i in 0 until arr.length()) {
                    val f = arr.optJSONObject(i) ?: continue
                    val id = f.opt("id") as? String ?: continue
                    if (!Payload.ID_RE.matches(id) || list.any { it.id == id }) continue
                    val name = (f.opt("name") as? String).orEmpty().trim().take(Payload.MAX_NAME)
                        .filterNot { Character.getType(it) == Character.CONTROL.toInt() }
                    list += Fav(id, name, emptyList())
                    if (list.size >= FavMerge.MAX_WATCH) break
                }
                if (list.isNotEmpty()) out[c] = list
            }
            out
        } catch (_: Exception) {
            emptyMap()
        }
    }
}

/**
 * The watch's city, for users with or without the phone app: the city picked on the watch, else the city of
 * the phone's favourites, else the city of the last Nearby fix, else Athens.
 */
object CityChoice {
    fun pick(manual: City?, phone: City?, lastFix: City?): City = manual ?: phone ?: lastFix ?: City.ATHENS
}
