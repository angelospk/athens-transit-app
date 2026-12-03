package gr.staseis.app.wear.core

/**
 * The compact caches built from `trips.json`: `s` = `[[name, lat, lon, id], ...]`,
 * `l` = `{line: {variant: [index into s, ...]}}` and `d` = `{"n": [terminus names], "s": [[bearing, name
 * index, ...] per stop], "h": {line: {variant: name index}}}`. Two TSV files:
 * - stops, one per line: `id \t lat \t lon \t line,line,... \t toward \t name`;
 * - variants, one per line: `line \t variant \t headsign \t id,id,...` (the stops in order).
 * Pure, so it is unit-tested; the streaming JSON reader (data/StopIndex) only collects the raw values.
 */
object StopIndexFormat {
    /** Bump when a TSV layout changes: the cache file names carry it, so old files are ignored. */
    const val VERSION = 3
    private val WS = Regex("[\\t\\r\\n]")
    private const val MAX_VARIANT_STOPS = 400

    /** One raw `s` row, as strings (numbers come as their text). */
    data class RawStop(val name: String?, val lat: String?, val lon: String?, val id: String?)

    /** One raw `l` entry: a line's variant and its indices into `s`. */
    data class RawVariant(val line: String, val variant: String, val idx: List<Int>)

    /** The raw `d`: terminus names, per stop [bearing, name index...], per line/variant a name index. */
    data class RawDirs(
        val names: List<String> = emptyList(),
        val perStop: List<List<Int?>> = emptyList(),
        val headsigns: Map<String, Map<String, Int>> = emptyMap(),
    )

    data class Built(val stops: List<IndexStop>, val variants: List<LineVariant>)

    private fun clean(s: String?, max: Int = Payload.MAX_NAME) = (s ?: "").replace(WS, " ").trim().take(max)

    private val BARE = mapOf('Ά' to 'Α', 'Έ' to 'Ε', 'Ή' to 'Η', 'Ί' to 'Ι', 'Ϊ' to 'Ι', 'Ό' to 'Ο', 'Ύ' to 'Υ', 'Ϋ' to 'Υ', 'Ώ' to 'Ω')

    /** Capitals without accents, as OASA writes names (as the phone's `towardOf`). */
    fun caps(s: String): String = s.uppercase().map { BARE[it] ?: it }.joinToString("")

    /**
     * Validated stops with their lines and direction («ΑΒΕΡΩΦ · ΖΩΓΡΑΦΟΥ», up to two termini), and the
     * variants as stop ids. Bad lines, ids and out-of-range indices are skipped.
     */
    fun build(rows: List<RawStop>, variants: List<RawVariant>, dirs: RawDirs = RawDirs()): Built {
        val lines = arrayOfNulls<MutableSet<String>>(rows.size)
        val ids = arrayOfNulls<String>(rows.size)
        val out = ArrayList<IndexStop>(rows.size)
        rows.forEachIndexed { i, r ->
            val id = r.id?.takeIf { Payload.ID_RE.matches(it) } ?: return@forEachIndexed
            r.lat?.toDoubleOrNull()?.takeIf { it.isFinite() && it in -90.0..90.0 } ?: return@forEachIndexed
            r.lon?.toDoubleOrNull()?.takeIf { it.isFinite() && it in -180.0..180.0 } ?: return@forEachIndexed
            ids[i] = id
        }
        val outVariants = ArrayList<LineVariant>()
        for (v in variants) {
            if (!Payload.LINE_RE.matches(v.line) || !Payload.ID_RE.matches(v.variant)) continue
            val stopIds = ArrayList<String>()
            for (i in v.idx) {
                if (i !in rows.indices) continue
                val id = ids[i] ?: continue
                (lines[i] ?: HashSet<String>().also { lines[i] = it }).add(v.line)
                if (stopIds.size < MAX_VARIANT_STOPS) stopIds += id
            }
            if (stopIds.size < 2) continue
            val h = dirs.headsigns[v.line]?.get(v.variant)?.let { dirs.names.getOrNull(it) }
            outVariants += LineVariant(v.line, v.variant, caps(clean(h)), stopIds)
        }
        rows.forEachIndexed { i, r ->
            val id = ids[i] ?: return@forEachIndexed
            val toward = dirs.perStop.getOrNull(i)?.drop(1)?.mapNotNull { k -> k?.let { dirs.names.getOrNull(it) } }
                ?.map { caps(clean(it, 40)) }?.filter { it.isNotEmpty() }?.distinct()?.take(2)?.joinToString(" · ")
                .orEmpty()
            out += IndexStop(
                id, clean(r.name), r.lat!!.toDouble(), r.lon!!.toDouble(),
                lines[i]?.sortedWith(LineOrder).orEmpty(), toward,
            )
        }
        return Built(out, outVariants)
    }

    fun encode(s: IndexStop): String =
        "${s.id}\t${s.lat}\t${s.lon}\t${s.lines.joinToString(",")}\t${s.toward}\t${s.name}"

    /** One TSV line back to a stop, or null when it is not valid. */
    fun decode(line: String): IndexStop? {
        val p = line.split('\t', limit = 6)
        if (p.size != 6 || !Payload.ID_RE.matches(p[0])) return null
        val lat = p[1].toDoubleOrNull() ?: return null
        val lon = p[2].toDoubleOrNull() ?: return null
        val lines = if (p[3].isEmpty()) emptyList() else p[3].split(',').filter { Payload.LINE_RE.matches(it) }
        return IndexStop(p[0], p[5], lat, lon, lines, p[4])
    }

    fun encodeVariant(v: LineVariant): String = "${v.line}\t${v.id}\t${v.headsign}\t${v.stops.joinToString(",")}"

    fun decodeVariant(line: String): LineVariant? {
        val p = line.split('\t', limit = 4)
        if (p.size != 4 || !Payload.LINE_RE.matches(p[0]) || !Payload.ID_RE.matches(p[1])) return null
        val stops = p[3].split(',').filter { Payload.ID_RE.matches(it) }
        if (stops.size < 2) return null
        return LineVariant(p[0], p[1], p[2].take(Payload.MAX_NAME), stops)
    }

    /** Natural order: numbers by value (040 = 40, before 137), then the rest alphabetically. */
    object LineOrder : Comparator<String> {
        private fun num(s: String) = s.takeWhile { it.isDigit() }.toIntOrNull()
        override fun compare(a: String, b: String): Int {
            val na = num(a)
            val nb = num(b)
            return when {
                na != null && nb != null && na != nb -> na.compareTo(nb)
                na != null && nb == null -> -1
                na == null && nb != null -> 1
                else -> a.compareTo(b)
            }
        }
    }
}
