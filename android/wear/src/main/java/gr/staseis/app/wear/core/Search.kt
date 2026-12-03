package gr.staseis.app.wear.core

/**
 * Stop and line search on the watch, from the local stop index. A port of the phone's search
 * (`lib/core/nearby.dart`: `fold`, `greeklish`, `greeklishKeys`, `stopHits`, `lineHits`), which follows the
 * web's (`src/lib/search.ts`): Greeklish keys, ranked stops, line numbers with or without leading zeros.
 * Keep the rules in step with the phone (`test/search_rank_test.dart`, `test/latin_search_test.dart`).
 */
object Search {
    const val MAX_STOPS = 8
    const val MAX_LINES = 4
    /** A stop of the same name within this distance of a hit is the other side of the road: listed next to it. */
    private const val TWIN_M = 150.0

    private val PLAIN = mapOf(
        'ά' to 'α', 'έ' to 'ε', 'ή' to 'η', 'ί' to 'ι', 'ϊ' to 'ι', 'ΐ' to 'ι', 'ό' to 'ο', 'ύ' to 'υ', 'ϋ' to 'υ',
        'ΰ' to 'υ', 'ώ' to 'ω', 'ς' to 'σ',
    )

    /** Lower case, no Greek accents, final sigma as σ. */
    fun fold(s: String): String {
        val lower = s.lowercase()
        val sb = StringBuilder(lower.length)
        for (c in lower) sb.append(PLAIN[c] ?: c)
        return sb.toString()
    }

    // Greeklish: a Greek name and a Latin query fold to one rough Latin key, so «syntagma», «sintagma» and
    // «Σύνταγμα» are one. Sounds written in more than one way fold to one letter (η ι υ ει οι → i, ω → o,
    // αι → e, θ th → q, χ ch h x ξ ks → x, β b μπ mp → v, ντ nt δ → d, γγ γκ ng → g); double letters are one.
    private val GREEK = mapOf(
        'α' to "a", 'β' to "v", 'γ' to "g", 'δ' to "d", 'ε' to "e", 'ζ' to "z", 'η' to "i", 'θ' to "th", 'ι' to "i",
        'κ' to "k", 'λ' to "l", 'μ' to "m", 'ν' to "n", 'ξ' to "ks", 'ο' to "o", 'π' to "p", 'ρ' to "r", 'σ' to "s",
        'τ' to "t", 'υ' to "y", 'φ' to "f", 'χ' to "ch", 'ψ' to "ps", 'ω' to "o",
    )
    private val LATIN = mapOf(
        "th" to "q", "ch" to "x", "kh" to "x", "ks" to "x", "ph" to "f", "gh" to "g", "dh" to "d", "ou" to "u",
        "au" to "av", "eu" to "ev", "ai" to "e", "ei" to "i", "oi" to "i", "mp" to "v", "mb" to "v", "nt" to "d",
        "gg" to "g", "gk" to "g", "ng" to "g", "b" to "v", "c" to "k", "h" to "x", "w" to "o", "y" to "i",
    )
    private val LATIN_RE = Regex(LATIN.keys.sortedByDescending { it.length }.joinToString("|"))
    private val GREEK_DIPHTHONG = Regex("[αε]υ|ου")
    private val GREEK_LETTER = Regex("[α-ω]")
    private val AF_BEFORE_CONSONANT = Regex("([ae])f(?=[^aeiouy\\s])")
    private val DOUBLED = Regex("(\\p{L})\\1+")
    private val LATIN_LETTER = Regex("[a-zA-Z]")
    private val AE_F = Regex("[ae]f$")

    /** What a last typed letter may still become with the next one («syn» may be «synt», ΣΥΝΤ = sid). */
    private val PAIR_START = mapOf(
        'n' to listOf("d", "g"), 'm' to listOf("v"), 'o' to listOf("u", "i"), 'a' to listOf("e"), 'e' to listOf("i"),
        't' to listOf("q"), 'c' to listOf("x"), 'k' to listOf("x"), 'p' to listOf("f", "v"), 'f' to listOf("v"),
    )

    /** The Greeklish key of [s]. */
    fun greeklish(s: String): String = fold(s)
        .replace(GREEK_DIPHTHONG) { "${GREEK[it.value[0]]}u" } // the υ of αυ ευ ου is not an i
        .replace(GREEK_LETTER) { GREEK[it.value[0]] ?: it.value }
        .replace("ph", "f")
        .replace(AF_BEFORE_CONSONANT) { "${it.groupValues[1]}v" } // «efkarpia» = «eukarpia»
        .replace(LATIN_RE) { LATIN.getValue(it.value) }
        .replace(DOUBLED) { it.groupValues[1] }

    fun hasLatin(q: String) = LATIN_LETTER.containsMatchIn(q)

    /** The keys of a query being typed: its own, and those its last letter may still turn into. */
    fun greeklishKeys(query: String): List<String> {
        val q = fold(query.trim())
        val full = greeklish(q)
        val next = if (q.isEmpty()) null else PAIR_START[q.last()]
        // «aph» may go on as «aphr» (ΑΦΡ = avr) or «aphi» (ΑΦΙ = afi).
        val out = if (AE_F.containsMatchIn(full)) listOf(full, full.dropLast(1) + "v") else listOf(full)
        if (next == null) return out
        val head = greeklish(q.dropLast(1))
        return LinkedHashSet<String>().apply {
            addAll(out)
            add(head + greeklish(q.takeLast(1)))
            next.forEach { add(head + it) }
        }.toList()
    }

    /** [query] is in [name] without accents and case; a Latin query also matches the Greek name. */
    fun nameMatches(name: String, query: String): Boolean =
        fold(name).contains(fold(query.trim())) || latinMatches(name, query)

    fun latinMatches(name: String, query: String): Boolean {
        if (!hasLatin(fold(query.trim()))) return false
        val g = greeklish(name)
        return greeklishKeys(query).any { g.contains(it) }
    }

    private fun wordStarts(name: String, q: String): Boolean {
        var i = name.indexOf(q)
        while (i >= 0) {
            if (i == 0 || !name[i - 1].isLetterOrDigit()) return true
            i = name.indexOf(q, i + 1)
        }
        return false
    }

    /** Items with a rank ≥ 0, by rank, then by their order in [items] (a stable sort). */
    private fun <T> rankSort(items: List<T>, rank: (T) -> Int): List<T> =
        items.mapIndexedNotNull { i, x -> rank(x).takeIf { it >= 0 }?.let { Triple(it, i, x) } }
            .sortedWith(compareBy({ it.first }, { it.second }))
            .map { it.third }

    /**
     * The stops whose name matches [q], best first: the name starts with it, a word starts with it, then the
     * name has it (a Latin query is matched as Greeklish). Each hit pulls in the same-name stops within 150 m
     * that follow it in the index (the other side of the road). At most [max]; from 2 letters.
     */
    fun stopHits(stops: List<IndexStop>, q: String, max: Int = MAX_STOPS): List<IndexStop> {
        val raw = fold(q.trim())
        if (raw.length < 2) return emptyList()
        val latin = hasLatin(raw)
        val qs = if (latin) greeklishKeys(raw) else listOf(raw)
        fun rank(i: Int): Int {
            val name = if (latin) greeklish(stops[i].name) else fold(stops[i].name)
            var best = -1
            for (k in qs) {
                val r = when {
                    name.startsWith(k) -> 0
                    wordStarts(name, k) -> 2
                    name.contains(k) -> 4
                    else -> -1
                }
                if (r >= 0 && (best < 0 || r < best)) best = r
            }
            return best
        }
        val ranked = rankSort(stops.indices.toList(), ::rank)
        val out = ArrayList<IndexStop>()
        val taken = HashSet<Int>()
        for (i in ranked) {
            if (out.size >= max) break
            if (i in taken) continue
            val s = stops[i]
            var k = i
            while (k < stops.size && out.size < max) {
                val o = stops[k]
                if (o.name == s.name && k !in taken && Nearest.haversineM(o.lat, o.lon, s.lat, s.lon) <= TWIN_M) {
                    taken += k
                    out += o
                }
                k++
            }
        }
        return out
    }

    private val LOOKALIKE = mapOf(
        'A' to 'Α', 'B' to 'Β', 'E' to 'Ε', 'Z' to 'Ζ', 'H' to 'Η', 'I' to 'Ι', 'K' to 'Κ', 'M' to 'Μ', 'N' to 'Ν',
        'O' to 'Ο', 'P' to 'Ρ', 'T' to 'Τ', 'Y' to 'Υ', 'X' to 'Χ',
    )
    private val LEADING_ZEROS = Regex("^0+(?=.)")

    /** A line id as typed: capitals, Latin look-alike letters as Greek. */
    fun normalizeLineId(id: String): String = id.trim().uppercase().map { LOOKALIKE[it] ?: it }.joinToString("")

    private fun noZeros(s: String) = s.replaceFirst(LEADING_ZEROS, "")

    /**
     * Lines whose number matches [q] («40» finds 040: the exact number first, then those that start with it),
     * best first, at most [max]. The watch has no line names, so it matches numbers only.
     */
    fun lineHits(lines: Collection<String>, q: String, max: Int = MAX_LINES): List<String> {
        if (fold(q.trim()).isEmpty()) return emptyList()
        val qid = fold(normalizeLineId(q))
        val qz = noZeros(qid)
        val sorted = lines.sortedWith(StopIndexFormat.LineOrder)
        return rankSort(sorted) { line ->
            val id = fold(normalizeLineId(line))
            val iz = noZeros(id)
            when {
                id == qid || iz == qz -> 0
                id.startsWith(qid) || iz.startsWith(qz) -> 1
                else -> -1
            }
        }.take(max)
    }
}
