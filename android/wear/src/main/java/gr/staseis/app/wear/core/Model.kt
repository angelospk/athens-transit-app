package gr.staseis.app.wear.core

/**
 * The cities the backend serves: Athens, Thessaloniki and the citybus.gr cities. An enum, never a URL from
 * outside: endpoints are hardcoded. The entries are generated from the phone's list (lib/core/city.dart) by
 * tool/gen_watch_cities.dart; a test fails when they drift.
 */
enum class City(
    val key: String,
    val nameEl: String,
    val nameEn: String,
    val api: String,
    val stopIndexUrl: String,
    val south: Double,
    val west: Double,
    val north: Double,
    val east: Double,
    val lat: Double,
    val lon: Double,
) {
    // BEGIN GENERATED (tool/gen_watch_cities.dart)
    ATHENS("athens", "Αθήνα", "Athens", "https://transit.haroldpoi.dev", "https://staseis.gr/trips.json", 37.5, 22.9, 38.5, 24.5, 37.9755, 23.7348),
    THESSALONIKI("thessaloniki", "Θεσσαλονίκη", "Thessaloniki", "https://transit-thess.haroldpoi.dev", "https://staseis.gr/trips-thessaloniki.json", 40.3, 22.6, 41.0, 23.4, 40.6325, 22.9409),
    AGRINIO("agrinio", "Αγρίνιο", "Agrinio", "https://staseis-rt.haroldpoi.dev/agq", "https://staseis.gr/trips-agrinio.json", 38.49, 20.87, 38.81, 21.64, 38.617, 21.415),
    ALEXANDROUPOLI("alexandroupoli", "Αλεξανδρούπολη", "Alexandroupoli", "https://staseis-rt.haroldpoi.dev/axd", "https://staseis.gr/trips-alexandroupoli.json", 40.81, 25.65, 41.05, 26.08, 40.855, 25.875),
    ARTA("arta", "Άρτα", "Arta", "https://staseis-rt.haroldpoi.dev/art", "https://staseis.gr/trips-arta.json", 38.99, 20.83, 39.21, 21.12, 39.131, 20.983),
    VEROIA("veroia", "Βέροια", "Veria", "https://staseis-rt.haroldpoi.dev/ver", "https://staseis.gr/trips-veroia.json", 40.43, 22.12, 40.64, 22.35, 40.538, 22.211),
    VOLOS("volos", "Βόλος", "Volos", "https://staseis-rt.haroldpoi.dev/vol", "https://staseis.gr/trips-volos.json", 39.27, 22.86, 39.42, 23.09, 39.367, 22.95),
    DRAMA("drama", "Δράμα", "Drama", "https://staseis-rt.haroldpoi.dev/dra", "https://staseis.gr/trips-drama.json", 41.06, 24.04, 41.22, 24.26, 41.147, 24.143),
    HERAKLION("heraklion", "Ηράκλειο", "Heraklion", "https://staseis-rt.haroldpoi.dev/her", "https://staseis.gr/trips-heraklion.json", 35.21, 25.02, 35.37, 25.24, 35.324, 25.135),
    IOANNINA("ioannina", "Ιωάννινα", "Ioannina", "https://staseis-rt.haroldpoi.dev/ioa", "https://staseis.gr/trips-ioannina.json", 39.51, 20.69, 39.79, 21.0, 39.65, 20.847),
    KAVALA("kavala", "Καβάλα", "Kavala", "https://staseis-rt.haroldpoi.dev/kva", "https://staseis.gr/trips-kavala.json", 40.89, 24.35, 40.98, 24.47, 40.939, 24.404),
    KASTORIA("kastoria", "Καστοριά", "Kastoria", "https://staseis-rt.haroldpoi.dev/kso", "https://staseis.gr/trips-kastoria.json", 40.45, 21.1, 40.6, 21.35, 40.512, 21.258),
    KATERINI("katerini", "Κατερίνη", "Katerini", "https://staseis-rt.haroldpoi.dev/kat", "https://staseis.gr/trips-katerini.json", 40.13, 22.37, 40.37, 22.63, 40.27, 22.5),
    CORFU("corfu", "Κέρκυρα", "Corfu", "https://staseis-rt.haroldpoi.dev/cfu", "https://staseis.gr/trips-corfu.json", 39.5, 19.77, 39.74, 19.96, 39.614, 19.88),
    KOZANI("kozani", "Κοζάνη", "Kozani", "https://staseis-rt.haroldpoi.dev/kzi", "https://staseis.gr/trips-kozani.json", 40.14, 21.67, 40.38, 21.94, 40.292, 21.79),
    KOMOTINI("komotini", "Κομοτηνή", "Komotini", "https://staseis-rt.haroldpoi.dev/kom", "https://staseis.gr/trips-komotini.json", 40.97, 25.25, 41.21, 25.56, 41.116, 25.401),
    LAMIA("lamia", "Λαμία", "Lamia", "https://staseis-rt.haroldpoi.dev/lam", "https://staseis.gr/trips-lamia.json", 38.78, 22.32, 38.97, 22.54, 38.894, 22.432),
    LARISSA("larissa", "Λάρισα", "Larissa", "https://staseis-rt.haroldpoi.dev/lra", "https://staseis.gr/trips-larissa.json", 39.53, 22.26, 39.8, 22.53, 39.631, 22.421),
    MESOLOGGI("mesologgi", "Μεσολόγγι", "Messolonghi", "https://staseis-rt.haroldpoi.dev/mes", "https://staseis.gr/trips-mesologgi.json", 38.32, 21.2, 38.53, 21.62, 38.394, 21.424),
    MITILINI("mitilini", "Μυτιλήνη", "Mytilene", "https://staseis-rt.haroldpoi.dev/mjt", "https://staseis.gr/trips-mitilini.json", 38.98, 26.38, 39.21, 26.65, 39.103, 26.543),
    NAOUSA("naousa", "Νάουσα", "Naoussa", "https://staseis-rt.haroldpoi.dev/nao", "https://staseis.gr/trips-naousa.json", 40.57, 21.99, 40.75, 22.28, 40.635, 22.125),
    XANTHI("xanthi", "Ξάνθη", "Xanthi", "https://staseis-rt.haroldpoi.dev/xan", "https://staseis.gr/trips-xanthi.json", 41.03, 24.82, 41.18, 24.98, 41.124, 24.898),
    PATRAS("patras", "Πάτρα", "Patras", "https://staseis-rt.haroldpoi.dev/pat", "https://staseis.gr/trips-patras.json", 38.12, 21.6, 38.34, 21.87, 38.23, 21.741),
    PTOLEMAIDA("ptolemaida", "Πτολεμαΐδα", "Ptolemaida", "https://staseis-rt.haroldpoi.dev/pto", "https://staseis.gr/trips-ptolemaida.json", 40.42, 21.51, 40.63, 21.88, 40.515, 21.675),
    SERRES("serres", "Σέρρες", "Serres", "https://staseis-rt.haroldpoi.dev/ser", "https://staseis.gr/trips-serres.json", 40.96, 23.42, 41.14, 23.68, 41.087, 23.552),
    CHALKIDA("chalkida", "Χαλκίδα", "Chalkida", "https://staseis-rt.haroldpoi.dev/cha", "https://staseis.gr/trips-chalkida.json", 38.33, 23.49, 38.55, 23.73, 38.459, 23.632),
    CHANIA("chania", "Χανιά", "Chania", "https://staseis-rt.haroldpoi.dev/chq", "https://staseis.gr/trips-chania.json", 35.44, 23.92, 35.58, 24.12, 35.507, 24.029),
    CHIOS("chios", "Χίος", "Chios", "https://staseis-rt.haroldpoi.dev/jkh", "https://staseis.gr/trips-chios.json", 38.27, 26.05, 38.45, 26.19, 38.348, 26.132),
    SALAMINA("salamina", "Σαλαμίνα", "Salamina", "https://staseis-rt.haroldpoi.dev/sal", "https://staseis.gr/trips-salamina.json", 37.85, 23.39, 38.03, 23.57, 37.958, 23.48),
    SKIATHOS("skiathos", "Σκιάθος", "Skiathos", "https://staseis-rt.haroldpoi.dev/jsi", "https://staseis.gr/trips-skiathos.json", 39.11, 23.37, 39.22, 23.54, 39.152, 23.455),
    // END GENERATED
    ;

    fun contains(lat: Double, lon: Double): Boolean = lat in south..north && lon in west..east

    companion object {
        fun fromKey(key: String?): City? = entries.firstOrNull { it.key == key }

        /**
         * The city whose box holds the point and whose centre is the nearest (the boxes overlap: Athens holds
         * Salamina and Chalkida), or null outside all.
         */
        fun at(lat: Double, lon: Double): City? = entries.filter { it.contains(lat, lon) }.minByOrNull { it.centreDist2(lat, lon) }
    }

    /** Squared distance in degrees (longitude scaled by the latitude) from the centre: only for ordering. */
    private fun centreDist2(la: Double, lo: Double): Double {
        val dx = (lo - lon) * Math.cos(Math.toRadians(la))
        val dy = la - lat
        return dx * dx + dy * dy
    }
}

/** A favourite stop synced from the phone. [lines] empty means all lines. */
data class Fav(val id: String, val name: String, val lines: List<String>)

data class FavsPayload(val city: City, val favs: List<Fav>)

/** One arrival. [atS] is the Unix second the bus is due; minutes are always shown relative to now. */
data class Arrival(
    val line: String,
    val headsign: String,
    val atS: Long,
    val delayS: Int?,
)

data class StopData(val id: String, val name: String, val arrivals: List<Arrival>)

/**
 * A stop from the local index, with the lines that serve it (sorted, may be empty) and the way the buses
 * leave it ([toward]: up to two termini, «ΑΒΕΡΩΦ · ΖΩΓΡΑΦΟΥ», empty when unknown).
 */
data class IndexStop(
    val id: String,
    val name: String,
    val lat: Double,
    val lon: Double,
    val lines: List<String> = emptyList(),
    val toward: String = "",
)

data class NearStop(val stop: IndexStop, val distanceM: Int)
