package gr.staseis.app.wear.data

import android.content.Context
import androidx.core.content.edit
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.CityChoice
import gr.staseis.app.wear.core.Fav
import gr.staseis.app.wear.core.FavEntry
import gr.staseis.app.wear.core.FavMerge
import gr.staseis.app.wear.core.FavsPayload
import gr.staseis.app.wear.core.WatchFavsFormat
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine

/** Favourites added on the watch, per city, in app-private SharedPreferences (see [WatchFavsFormat]). */
object WatchFavStore {
    private const val PREFS = "watch_favs"
    private const val KEY = "json"
    private val state = MutableStateFlow<Map<City, List<Fav>>>(emptyMap())
    @Volatile private var loaded = false

    private fun prefs(ctx: Context) = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun flow(ctx: Context): StateFlow<Map<City, List<Fav>>> {
        get(ctx)
        return state
    }

    fun get(ctx: Context): Map<City, List<Fav>> {
        if (!loaded) synchronized(this) {
            if (!loaded) {
                state.value = WatchFavsFormat.decode(prefs(ctx).getString(KEY, null))
                loaded = true
            }
        }
        return state.value
    }

    private fun save(ctx: Context, m: Map<City, List<Fav>>) = synchronized(this) {
        prefs(ctx).edit { putString(KEY, WatchFavsFormat.encode(m)) }
        state.value = m
        loaded = true
    }

    /** Returns false when the list is full or the stop is already there. */
    @Synchronized
    fun add(ctx: Context, city: City, f: Fav): Boolean {
        val m = get(ctx)
        val before = m[city].orEmpty()
        val after = FavMerge.add(before, f)
        if (after == before) return false
        save(ctx, m + (city to after))
        return true
    }

    @Synchronized
    fun remove(ctx: Context, city: City, id: String) {
        val m = get(ctx)
        val after = FavMerge.remove(m[city].orEmpty(), id)
        save(ctx, if (after.isEmpty()) m - city else m + (city to after))
    }

    /** The phone now has these stops: its entries take over. */
    @Synchronized
    fun prune(ctx: Context, phone: FavsPayload) {
        val m = get(ctx)
        val after = FavMerge.prune(m, phone)
        if (after != m) save(ctx, after)
    }
}

/** The watch's city (see [CityChoice]): the one picked on the watch, and the city of the last Nearby fix. */
object CityStore {
    private const val PREFS = "city"
    private val manual = MutableStateFlow<City?>(null)
    private val lastFix = MutableStateFlow<City?>(null)
    @Volatile private var loaded = false

    private fun prefs(ctx: Context) = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(ctx: Context) {
        if (!loaded) synchronized(this) {
            if (!loaded) {
                manual.value = City.fromKey(prefs(ctx).getString("manual", null))
                lastFix.value = City.fromKey(prefs(ctx).getString("fix", null))
                loaded = true
            }
        }
    }

    fun manual(ctx: Context): City? {
        load(ctx)
        return manual.value
    }

    fun setManual(ctx: Context, city: City) {
        load(ctx)
        prefs(ctx).edit { putString("manual", city.key) }
        manual.value = city
    }

    /** Only the city is kept, never the position. */
    fun setLastFix(ctx: Context, city: City) {
        load(ctx)
        if (lastFix.value == city) return
        prefs(ctx).edit { putString("fix", city.key) }
        lastFix.value = city
    }

    fun current(ctx: Context): City {
        load(ctx)
        return CityChoice.pick(manual.value, FavStore.get(ctx)?.city, lastFix.value)
    }

    fun flow(ctx: Context): Flow<City> {
        load(ctx)
        return combine(manual, lastFix, FavStore.flow(ctx)) { m, f, p -> CityChoice.pick(m, p?.city, f) }
    }
}

/** The favourites shown everywhere (list, stop screen, tile, complication): the merge of both sources. */
object Favourites {
    data class Current(val city: City, val entries: List<FavEntry>)

    fun current(ctx: Context): Current {
        val city = CityStore.current(ctx)
        return Current(city, FavMerge.merge(FavStore.get(ctx), WatchFavStore.get(ctx)[city].orEmpty(), city))
    }

    fun flow(ctx: Context): Flow<Current> =
        combine(CityStore.flow(ctx), FavStore.flow(ctx), WatchFavStore.flow(ctx)) { city, phone, watch ->
            Current(city, FavMerge.merge(phone, watch[city].orEmpty(), city))
        }
}
