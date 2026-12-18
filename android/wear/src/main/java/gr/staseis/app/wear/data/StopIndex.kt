package gr.staseis.app.wear.data

import android.content.Context
import android.util.JsonReader
import android.util.JsonToken
import androidx.core.content.edit
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.IndexStop
import gr.staseis.app.wear.core.LineVariant
import gr.staseis.app.wear.core.StopIndexFormat
import gr.staseis.app.wear.core.StopIndexFormat.RawDirs
import gr.staseis.app.wear.core.StopIndexFormat.RawStop
import gr.staseis.app.wear.core.StopIndexFormat.RawVariant
import java.io.File
import java.io.InputStreamReader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** A city's index in memory: the stops (index order), by id, and each line's variants. */
class LoadedIndex(val stops: List<IndexStop>, val variants: Map<String, List<LineVariant>>) {
    val byId: Map<String, IndexStop> = stops.associateBy { it.id }
}

/**
 * The stop index (`trips.json`), reduced to its stops (with their lines and direction) and each line's
 * variants as ordered stop ids, kept as two compact TSV files in app-private storage (see
 * [StopIndexFormat]). Refreshed at most weekly with a conditional GET.
 */
object StopIndex {
    private const val MAX_INDEX_BYTES = 8L * 1024 * 1024
    private const val WEEK_MS = 7L * 24 * 3600 * 1000
    private const val PREFS = "stop_index"

    private val mutex = Mutex()
    private val memory = java.util.concurrent.ConcurrentHashMap<City, LoadedIndex>()

    private fun file(ctx: Context, city: City) =
        File(ctx.applicationContext.filesDir, "stops-v${StopIndexFormat.VERSION}-${city.key}.tsv")

    private fun linesFile(ctx: Context, city: City) =
        File(ctx.applicationContext.filesDir, "lines-v${StopIndexFormat.VERSION}-${city.key}.tsv")

    /** Files of older formats: format 1 had no version in the name. */
    private fun removeOld(ctx: Context, city: City) {
        val dir = ctx.applicationContext.filesDir
        File(dir, "stops-${city.key}.tsv").delete()
        for (v in 2 until StopIndexFormat.VERSION) {
            File(dir, "stops-v$v-${city.key}.tsv").delete()
            File(dir, "lines-v$v-${city.key}.tsv").delete()
        }
    }

    /** The stops of [city] (see [index]). */
    suspend fun stops(ctx: Context, city: City): List<IndexStop> = index(ctx, city)?.stops.orEmpty()

    /** The index already in memory, without any I/O (null when not loaded yet). */
    fun loaded(city: City): LoadedIndex? = memory[city]

    /**
     * The index of [city]. With a cached index it returns at once and, when the index is over a week old,
     * refreshes it in the background (an unreachable server must not delay Nearby). Without one it has to
     * download first. Null on failure.
     */
    suspend fun index(ctx: Context, city: City): LoadedIndex? = withContext(Dispatchers.IO) {
        val app = ctx.applicationContext
        removeOld(app, city)
        val f = file(app, city)
        val lf = linesFile(app, city)
        if (!f.exists() || !lf.exists()) {
            mutex.withLock { if (!f.exists() || !lf.exists()) tryDownload(app, city, f, lf) }
        } else if (isDue(app, city)) {
            AppScope.launch { mutex.withLock { if (isDue(app, city)) tryDownload(app, city, f, lf) } }
        }
        memory[city]?.let { return@withContext it }
        val loaded = try {
            if (f.exists() && lf.exists()) {
                val stops = f.bufferedReader().useLines { l -> l.mapNotNull(StopIndexFormat::decode).toList() }
                val variants = lf.bufferedReader().useLines { l -> l.mapNotNull(StopIndexFormat::decodeVariant).toList() }
                LoadedIndex(stops, variants.groupBy { it.line })
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
        if (loaded != null && loaded.stops.isNotEmpty()) memory[city] = loaded
        loaded?.takeIf { it.stops.isNotEmpty() }
    }

    private fun isDue(ctx: Context, city: City): Boolean {
        val checked = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong("${city.key}.checked", 0)
        return System.currentTimeMillis() - checked > WEEK_MS
    }

    private fun tryDownload(ctx: Context, city: City, f: File, lf: File) {
        try {
            download(ctx, city, f, lf)
        } catch (_: Exception) {
            // Keep the old file, if any; try again next time.
        }
    }

    private fun download(ctx: Context, city: City, f: File, lf: File) {
        val prefs = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val have = f.exists() && lf.exists()
        // Without the file (first run, or a new cache format) never send validators: a 304 would leave us empty.
        val r = Http.open(
            city.stopIndexUrl,
            etag = if (have) prefs.getString("${city.key}.etag", null) else null,
            lastModified = if (have) prefs.getString("${city.key}.lm", null) else null,
        )
        try {
            when (r.code) {
                304 -> {}
                200 -> {
                    val built = Http.CappedInputStream(r.conn.inputStream, MAX_INDEX_BYTES).use { input ->
                        parse(JsonReader(InputStreamReader(input, Charsets.UTF_8)))
                    }
                    if (built.stops.isEmpty()) return
                    // The variants first: the stops file is what marks the index as present.
                    val ltmp = File(lf.parentFile, lf.name + ".tmp")
                    ltmp.bufferedWriter().use { out ->
                        built.variants.forEach { out.write(StopIndexFormat.encodeVariant(it)); out.write("\n") }
                    }
                    ltmp.renameTo(lf)
                    val tmp = File(f.parentFile, f.name + ".tmp")
                    tmp.bufferedWriter().use { out ->
                        built.stops.forEach { out.write(StopIndexFormat.encode(it)); out.write("\n") }
                    }
                    tmp.renameTo(f)
                    memory.remove(city)
                    prefs.edit {
                        putString("${city.key}.etag", r.etag)
                        putString("${city.key}.lm", r.lastModified)
                    }
                }
                else -> return
            }
            prefs.edit { putLong("${city.key}.checked", System.currentTimeMillis()) }
        } finally {
            r.conn.disconnect()
        }
    }

    /** Streams `{"s":[[name,lat,lon,id],...], "l":{line:{variant:[i,...]}}, "d":{...}}`; skips anything else. */
    private fun parse(reader: JsonReader): StopIndexFormat.Built {
        val rows = ArrayList<RawStop>(9000)
        val variants = ArrayList<RawVariant>()
        var dirs = RawDirs()
        reader.beginObject()
        while (reader.hasNext()) {
            when (reader.nextName()) {
                "s" -> if (reader.peek() == JsonToken.BEGIN_ARRAY) readStops(reader, rows) else reader.skipValue()
                "l" -> if (reader.peek() == JsonToken.BEGIN_OBJECT) readLines(reader, variants) else reader.skipValue()
                "d" -> if (reader.peek() == JsonToken.BEGIN_OBJECT) dirs = readDirs(reader) else reader.skipValue()
                else -> reader.skipValue()
            }
        }
        reader.endObject()
        return StopIndexFormat.build(rows, variants, dirs)
    }

    private fun intOrNull(reader: JsonReader): Int? {
        if (reader.peek() != JsonToken.NUMBER) {
            reader.skipValue()
            return null
        }
        val d = reader.nextDouble()
        return if (d >= 0 && d < Int.MAX_VALUE && d == Math.floor(d)) d.toInt() else null
    }

    /** `d`: `n` terminus names, `s` per stop `[bearing, name index...]`, `h` `{line:{variant:name index}}`. */
    private fun readDirs(reader: JsonReader): RawDirs {
        val names = ArrayList<String>()
        val perStop = ArrayList<List<Int?>>()
        val heads = HashMap<String, Map<String, Int>>()
        reader.beginObject()
        while (reader.hasNext()) {
            val key = reader.nextName()
            when {
                key == "n" && reader.peek() == JsonToken.BEGIN_ARRAY -> {
                    reader.beginArray()
                    while (reader.hasNext()) names += if (reader.peek() == JsonToken.STRING) reader.nextString() else {
                        reader.skipValue(); ""
                    }
                    reader.endArray()
                }
                key == "s" && reader.peek() == JsonToken.BEGIN_ARRAY -> {
                    reader.beginArray()
                    while (reader.hasNext()) {
                        if (reader.peek() != JsonToken.BEGIN_ARRAY) {
                            reader.skipValue()
                            perStop += emptyList<Int?>()
                            continue
                        }
                        val e = ArrayList<Int?>(3)
                        reader.beginArray()
                        while (reader.hasNext()) if (e.size < 4) e += intOrNull(reader) else reader.skipValue()
                        reader.endArray()
                        perStop += e
                    }
                    reader.endArray()
                }
                key == "h" && reader.peek() == JsonToken.BEGIN_OBJECT -> {
                    reader.beginObject()
                    while (reader.hasNext()) {
                        val line = reader.nextName()
                        if (reader.peek() != JsonToken.BEGIN_OBJECT) {
                            reader.skipValue()
                            continue
                        }
                        val m = HashMap<String, Int>()
                        reader.beginObject()
                        while (reader.hasNext()) {
                            val v = reader.nextName()
                            intOrNull(reader)?.let { m[v] = it }
                        }
                        reader.endObject()
                        heads[line] = m
                    }
                    reader.endObject()
                }
                else -> reader.skipValue()
            }
        }
        reader.endObject()
        return RawDirs(names, perStop, heads)
    }

    private fun scalar(reader: JsonReader): String? = when (reader.peek()) {
        JsonToken.STRING, JsonToken.NUMBER -> reader.nextString()
        else -> {
            reader.skipValue()
            null
        }
    }

    private fun readStops(reader: JsonReader, rows: MutableList<RawStop>) {
        reader.beginArray()
        while (reader.hasNext()) {
            if (reader.peek() != JsonToken.BEGIN_ARRAY) {
                // Keep the index positions of `s` intact for `l`.
                reader.skipValue()
                rows += RawStop(null, null, null, null)
                continue
            }
            reader.beginArray()
            val v = ArrayList<String?>(4)
            while (reader.hasNext()) {
                if (v.size < 4) v += scalar(reader) else reader.skipValue()
            }
            reader.endArray()
            rows += RawStop(v.getOrNull(0), v.getOrNull(1), v.getOrNull(2), v.getOrNull(3))
        }
        reader.endArray()
    }

    private fun readLines(reader: JsonReader, out: MutableList<RawVariant>) {
        reader.beginObject()
        while (reader.hasNext()) {
            val line = reader.nextName()
            if (reader.peek() != JsonToken.BEGIN_OBJECT) {
                reader.skipValue()
                continue
            }
            reader.beginObject()
            while (reader.hasNext()) {
                val variant = reader.nextName()
                if (reader.peek() != JsonToken.BEGIN_ARRAY) {
                    reader.skipValue()
                    continue
                }
                val idx = ArrayList<Int>()
                reader.beginArray()
                while (reader.hasNext()) {
                    if (reader.peek() == JsonToken.NUMBER) {
                        val d = reader.nextDouble()
                        if (d >= 0 && d < Int.MAX_VALUE && d == Math.floor(d)) idx += d.toInt()
                    } else {
                        reader.skipValue()
                    }
                }
                reader.endArray()
                out += RawVariant(line, variant, idx)
            }
            reader.endObject()
        }
        reader.endObject()
    }
}
