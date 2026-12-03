package gr.staseis.app.wear.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FavMergeTest {
    private val a = Fav("1", "ΣΥΝΤΑΓΜΑ", listOf("040"))
    private val b = Fav("2", "ΠΑΠΑΣΠΥΡΟΥ", emptyList())
    private val c = Fav("3", "ΚΗΦΙΣΙΑ", emptyList())
    private val phone = FavsPayload(City.ATHENS, listOf(a, b))

    @Test fun phoneFirstThenWatchOnly() {
        val m = FavMerge.merge(phone, listOf(c, Fav("1", "ΣΥΝΤΑΓΜΑ", emptyList())), City.ATHENS)
        assertEquals(listOf("1", "2", "3"), m.map { it.fav.id })
        assertEquals(listOf(true, true, false), m.map { it.fromPhone })
        assertEquals(listOf("040"), m[0].fav.lines) // the phone's line filter wins
    }

    @Test fun noPhoneOnlyTheWatchList() {
        val m = FavMerge.merge(null, listOf(c), City.ATHENS)
        assertEquals(listOf(FavEntry(c, false)), m)
    }

    @Test fun phoneFavouritesOfAnotherCityAreNotShown() {
        assertEquals(listOf("3"), FavMerge.merge(phone, listOf(c), City.THESSALONIKI).map { it.fav.id })
    }

    @Test fun addRemoveAndCap() {
        assertEquals(listOf(c), FavMerge.add(emptyList(), c))
        assertEquals(listOf(c), FavMerge.add(listOf(c), c))
        val full = (1..FavMerge.MAX_WATCH).map { Fav("$it", "", emptyList()) }
        assertEquals(full, FavMerge.add(full, Fav("99", "", emptyList())))
        assertTrue(FavMerge.remove(listOf(c), "3").isEmpty())
    }

    @Test fun phoneTakesOverStopsAddedOnTheWatch() {
        val watch = mapOf(City.ATHENS to listOf(Fav("2", "", emptyList()), c), City.THESSALONIKI to listOf(Fav("2", "", emptyList())))
        val after = FavMerge.prune(watch, phone)
        assertEquals(listOf(c), after[City.ATHENS])
        assertEquals(listOf("2"), after[City.THESSALONIKI]!!.map { it.id }) // another city is untouched
    }

    @Test fun watchListRoundTripAndValidation() {
        val m = mapOf(City.ATHENS to listOf(c, Fav("4", "ΑΓ. ΙΩΑΝΝΗΣ", emptyList())), City.THESSALONIKI to listOf(b))
        assertEquals(m, WatchFavsFormat.decode(WatchFavsFormat.encode(m)))
        assertTrue(WatchFavsFormat.decode(null).isEmpty())
        assertTrue(WatchFavsFormat.decode("garbage").isEmpty())
        assertTrue(WatchFavsFormat.decode("""{"v":2,"cities":{"athens":[{"id":"1"}]}}""").isEmpty())
        val bad = WatchFavsFormat.decode(
            """{"v":1,"cities":{"athens":[{"id":"bad id!"},{"id":"5","name":"Α\u0007Β"},{"id":"5"},7],"rome":[{"id":"1"}]}}""",
        )
        assertEquals(mapOf(City.ATHENS to listOf(Fav("5", "ΑΒ", emptyList()))), bad)
    }

    @Test fun cityChoice() {
        assertEquals(City.ATHENS, CityChoice.pick(null, null, null))
        assertEquals(City.THESSALONIKI, CityChoice.pick(null, null, City.THESSALONIKI))
        assertEquals(City.ATHENS, CityChoice.pick(null, City.ATHENS, City.THESSALONIKI)) // the phone's city
        assertEquals(City.THESSALONIKI, CityChoice.pick(City.THESSALONIKI, City.ATHENS, City.ATHENS)) // picked on the watch
    }
}
