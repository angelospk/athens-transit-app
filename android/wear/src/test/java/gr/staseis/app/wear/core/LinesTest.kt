package gr.staseis.app.wear.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LinesTest {
    private val stops = listOf(
        IndexStop("P", "ΠΕΙΡΑΙΑΣ", 37.9420, 23.6465),
        IndexStop("K", "ΚΑΛΛΙΘΕΑ", 37.9550, 23.7000),
        IndexStop("S", "ΣΥΝΤΑΓΜΑ", 37.9755, 23.7348),
        IndexStop("S2", "ΣΥΝΤΑΓΜΑ (ΕΝΑΛΛΑΚΤΙΚΗ)", 37.9790, 23.7300), // ~500 m from S
        IndexStop("A", "ΑΚΑΔΗΜΙΑ", 37.9800, 23.7330),
    ).associateBy { it.id }

    private fun v(id: String, vararg s: String, h: String = "") = LineVariant("040", id, h, s.toList())

    @Test fun groupedByTerminusInWebOrder() {
        val d = Directions.of(listOf(v("5513", "S", "K", "P"), v("5512", "P", "K", "S"), v("5535", "P", "S")), stops::get)
        assertEquals(listOf("ΣΥΝΤΑΓΜΑ", "ΠΕΙΡΑΙΑΣ"), d.map { it.to }) // 5512 sorts first
        assertEquals(listOf("5512", "5535"), d[0].variants)
        assertEquals(listOf("P", "K", "S"), d[0].stops) // the longest variant
    }

    @Test fun aThirdEndNearATerminusJoinsIt() {
        val d = Directions.of(
            listOf(v("1", "P", "K", "S"), v("4", "K", "S"), v("2", "S", "K", "P"), v("3", "P", "K", "A", "S2")),
            stops::get,
        )
        assertEquals(2, d.size)
        // S2 has the fewest variants (with P), and S is within 1 km: S2 joins S.
        assertEquals(listOf("1", "4", "3"), d.first { it.to == "ΣΥΝΤΑΓΜΑ" }.variants)
        assertEquals(listOf("P", "K", "A", "S2"), d.first { it.to == "ΣΥΝΤΑΓΜΑ" }.stops)
    }

    @Test fun throughAStopKeepsOnlyTheRoutesThatServeIt() {
        val all = listOf(v("1", "P", "K", "S"), v("2", "P", "A", "S", "S"), v("3", "S", "P"))
        val via = Directions.of(all, stops::get, through = "K")
        assertEquals(1, via.size)
        assertEquals(listOf("P", "K", "S"), via.single().stops)
        assertTrue(Directions.of(all, stops::get, through = "nowhere").isEmpty())
    }

    @Test fun loopsWithTheSameTerminusNameGetTheirHeadsign() {
        val named = stops + ("S3" to IndexStop("S3", "ΣΥΝΤΑΓΜΑ", 38.5, 23.0))
        val d = Directions.of(listOf(v("1", "P", "S", h = "ΑΠΟ ΠΑΤΗΣΙΩΝ"), v("2", "K", "S3", h = "ΑΠΟ ΣΤΑΔΙΟΥ")), named::get)
        assertEquals(listOf("ΣΥΝΤΑΓΜΑ (ΑΠΟ ΠΑΤΗΣΙΩΝ)", "ΣΥΝΤΑΓΜΑ (ΑΠΟ ΣΤΑΔΙΟΥ)"), d.map { it.to })
    }

    @Test fun liveDecodeIsDefensive() {
        val live = LineLiveFormat.decode(
            """{"line":"040","next_update_at":1796082000,"vehicles":[
              {"variant":"5512","next_stop_id":"K"},
              {"variant":5513,"next_stop_id":"S"},
              {"variant":null,"next_stop_id":"S"},
              {"variant":"5512","next_stop_id":null,"at_terminus":true},
              {"variant":"5512","next_stop_id":"bad id!"},
              "garbage"]}""",
        )!!
        assertEquals(1796082000L, live.nextUpdateS)
        assertEquals(5, live.buses.size)
        assertNull(LineLiveFormat.decode("not json"))
        assertTrue(LineLiveFormat.decode("{}")!!.buses.isEmpty())

        val dir = Direction("ΣΥΝΤΑΓΜΑ", listOf("5512"), listOf("P", "K", "S"))
        // 5512 → K; 5513 is the other way; no variant → S; at the terminus → P; a bad stop id is dropped.
        assertEquals(mapOf("K" to 1, "S" to 1, "P" to 1), LineLiveFormat.busesAt(live, dir))
    }
}
