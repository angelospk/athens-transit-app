package gr.staseis.app.wear.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same cases as the phone's test/latin_search_test.dart and test/search_rank_test.dart. */
class SearchTest {
    private fun m(name: String, q: String) = Search.nameMatches(name, q)

    @Test fun latinFindsGreekTheWayPeopleTypeIt() {
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "syntagma"))
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "sintagma"))
        assertTrue(m("ΚΗΦΙΣΙΑ", "Kifisia"))
        assertTrue(m("ΠΕΙΡΑΙΑΣ", "peir"))
        assertTrue(m("ΧΑΛΑΝΔΡΙ", "chalandri"))
        assertTrue(m("ΧΑΛΑΝΔΡΙ", "halandri"))
        assertTrue(m("ΘΗΣΕΙΟ", "thiseio"))
        assertTrue(m("ΜΑΡΟΥΣΙ", "marousi"))
        assertTrue(m("ΒΟΥΛΑ", "voula"))
        assertTrue(m("ΗΛΙΟΥΠΟΛΗ", "ilioupoli"))
        assertTrue(m("ΑΙΓΑΛΕΩ", "egaleo"))
        assertTrue(m("ΑΙΓΑΛΕΩ", "aigaleo"))
        assertTrue(m("ΕΙΡΗΝΗ", "irini"))
        assertTrue(m("ΕΥΑΓΓΕΛΙΣΜΟΣ", "evangelismos"))
        assertTrue(m("ΞΕΝΙΑ", "ksenia"))
        assertTrue(m("ΞΕΝΙΑ", "xenia"))
        assertTrue(m("ΜΠΡΑΧΑΜΙ", "brahami"))
        assertTrue(m("ΝΤΑΒΑΚΗ", "davaki"))
        assertTrue(m("ΑΜΠΕΛΟΚΗΠΟΙ", "ampelokipi"))
        assertTrue(m("ΑΜΠΕΛΟΚΗΠΟΙ", "abelokipoi"))
        assertFalse(m("ΑΚΡΟΠΟΛΗ", "syntagma"))
        assertFalse(m("ΑΚΡΟΠΟΛΗ", "egaleo"))
    }

    @Test fun halfTypedLatinAlreadyFinds() {
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "syn"))
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "synt"))
        assertTrue(m("ΑΜΠΕΛΟΚΗΠΟΙ", "amp"))
    }

    @Test fun greekWithoutAccentsAnyCase() {
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "σύνταγ"))
        assertTrue(m("ΣΥΝΤΑΓΜΑ", "Σύνταγμα"))
        assertFalse(m("ΣΥΝΤΑΓΜΑ", "ομον"))
        assertFalse(Search.latinMatches("ΔΙΑΣΤΑΥΡΩΣΗ", "ταυρ"))
    }

    private fun s(id: String, name: String, lat: Double, lon: Double) = IndexStop(id, name, lat, lon)

    @Test fun stopsRankedStartThenWordThenInside() {
        val stops = listOf(
            s("0", "ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ", 37.975, 23.735), // a word starts with it
            s("1", "ΑΣΥΝΤΑΓΜΑΤΙΣΤΟΙ", 37.990, 23.700), // only inside a word
            s("2", "ΣΥΝΤΑΓΜΑ", 37.976, 23.736), // starts with it
            s("3", "ΣΥΝΤΑΓΜΑ", 37.9761, 23.7362), // the same stop across the road
        )
        assertEquals(listOf("2", "3", "0", "1"), Search.stopHits(stops, "συνταγμ").map { it.id })
        assertEquals(listOf("2", "3", "0", "1"), Search.stopHits(stops, "syntagm").map { it.id })
        assertEquals(listOf("2", "3", "0", "1"), Search.stopHits(stops, "Σύνταγμ").map { it.id })
    }

    @Test fun aCapKeepsTheBest() {
        val stops = (0 until 8).map { s("$it", "ΟΔΟΣ ΚΗΦΙΣΙΑΣ $it", 37.9 + it * .01, 23.7) } + s("8", "ΚΗΦΙΣΙΑ", 38.07, 23.81)
        assertEquals("8", Search.stopHits(stops, "κηφισια", max = 3).first().id)
        assertEquals(3, Search.stopHits(stops, "kifisia", max = 3).size)
    }

    @Test fun oneLetterIsNoStopSearch() {
        assertTrue(Search.stopHits(listOf(s("1", "ΣΥΝΤΑΓΜΑ", 0.0, 0.0)), "σ").isEmpty())
        assertTrue(Search.stopHits(listOf(s("1", "ΣΥΝΤΑΓΜΑ", 0.0, 0.0)), "  ").isEmpty())
    }

    @Test fun linesByNumber() {
        val lines = listOf("400", "040", "140", "Α1", "Χ95", "1")
        assertEquals(listOf("040", "400"), Search.lineHits(lines, "40"))
        assertEquals(listOf("040", "400"), Search.lineHits(lines, "040"))
        assertEquals(listOf("Α1"), Search.lineHits(lines, "a1")) // Latin look-alike
        assertEquals(listOf("Χ95"), Search.lineHits(lines, "x95"))
        assertEquals(listOf("1", "140"), Search.lineHits(lines, "1").take(2))
        assertTrue(Search.lineHits(lines, "syntagma").isEmpty())
        assertTrue(Search.lineHits(lines, " ").isEmpty())
    }
}
