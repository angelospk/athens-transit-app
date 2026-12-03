package gr.staseis.app.wear.core

import gr.staseis.app.wear.core.StopIndexFormat.RawDirs
import gr.staseis.app.wear.core.StopIndexFormat.RawStop
import gr.staseis.app.wear.core.StopIndexFormat.RawVariant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StopIndexFormatTest {
    // Three stops all named ΣΥΝΤΑΓΜΑ near Syntagma (the watchOS case), plus one far away.
    private val rows = listOf(
        RawStop("ΣΥΝΤΑΓΜΑ", "37.9755", "23.7348", "1001"),
        RawStop("ΣΥΝΤΑΓΜΑ", "37.9760", "23.7350", "1002"),
        RawStop("ΣΥΝΤΑΓΜΑ", "37.9750", "23.7340", "1003"),
        RawStop("ΠΕΙΡΑΙΑΣ", "37.9420", "23.6465", "2001"),
    )
    private val l = listOf(
        "11" to listOf(0, 1), "2" to listOf(0), "1" to listOf(0, 3), "4" to listOf(0),
        "040" to listOf(0, 3), "Α2" to listOf(0), "137" to listOf(0), "550" to listOf(2), "2" to listOf(0, 2),
    ).mapIndexed { i, (line, idx) -> RawVariant(line, "${100 + i}", idx) }

    private fun v(line: String, idx: List<Int>) = listOf(RawVariant(line, "1", idx))

    @Test fun nearestStopsCarryTheirLines() {
        val stops = StopIndexFormat.build(rows, l).stops
        val near = Nearest.nearest(stops, 37.9755, 23.7348)
        assertEquals(listOf("1001", "1002", "1003"), near.map { it.stop.id }) // ~0, 57, 88 m
        assertEquals(listOf("1", "2", "4", "11", "040", "137", "Α2"), near[0].stop.lines)
        assertEquals(listOf("11"), near[1].stop.lines)
        assertEquals(listOf("2", "550"), near[2].stop.lines)
        assertEquals("0 m · 1, 2, 4, 11 +3", Format.nearbyLabel(near[0]))
        assertEquals("70 m · 2, 550", Format.nearbyLabel(NearStop(near[2].stop, 70)))
    }

    @Test fun malformedLinesGiveNoLines() {
        val bad = listOf(
            RawVariant("1", "1", listOf(-1, 99, Int.MAX_VALUE)),
            RawVariant("bad line!", "2", listOf(0, 1)),
            RawVariant("", "3", listOf(0)),
            RawVariant("123456789", "4", listOf(0)),
            RawVariant("7", "bad variant!", listOf(0, 1)),
        )
        val built = StopIndexFormat.build(rows, bad)
        built.stops.forEach { assertTrue(it.id, it.lines.isEmpty()) }
        assertTrue(built.variants.isEmpty())
        StopIndexFormat.build(rows, emptyList()).stops.forEach { assertTrue(it.lines.isEmpty()) }
        val near = Nearest.nearest(built.stops, 37.9755, 23.7348)
        assertEquals("0 m", Format.nearbyLabel(near[0]))
    }

    @Test fun badRowsSkippedButIndicesKept() {
        val r = listOf(
            RawStop(null, null, null, null), // a malformed `s` entry keeps its index
            RawStop("A", "x", "23.7", "1"),
            RawStop("B", "37.9", "23.7", "bad id"),
            RawStop("C\tD\nE", "37.9", "23.7", "3"),
        )
        val out = StopIndexFormat.build(r, v("7", listOf(3))).stops
        assertEquals(1, out.size)
        assertEquals(IndexStop("3", "C D E", 37.9, 23.7, listOf("7")), out[0])
    }

    @Test fun tsvRoundTrip() {
        StopIndexFormat.build(rows, l).stops.forEach { assertEquals(it, StopIndexFormat.decode(StopIndexFormat.encode(it))) }
        assertNull(StopIndexFormat.decode("1001\t37.9\t23.7\tΣΥΝΤΑΓΜΑ")) // format 1 line
        assertNull(StopIndexFormat.decode("1001\t37.9\t23.7\t1,2\tΣΥΝΤΑΓΜΑ")) // format 2 line
        assertNull(StopIndexFormat.decode("garbage"))
        assertEquals(listOf("1"), StopIndexFormat.decode("9\t1.0\t2.0\t1,bad line,\t\tX")!!.lines)
        StopIndexFormat.build(rows, l).variants.forEach {
            assertEquals(it, StopIndexFormat.decodeVariant(StopIndexFormat.encodeVariant(it)))
        }
        assertNull(StopIndexFormat.decodeVariant("040\t5512\t\t1001")) // one stop is not a route
        assertNull(StopIndexFormat.decodeVariant("bad line!\t1\t\t1,2"))
    }

    @Test fun variantsKeepTheStopOrderAsIds() {
        // A bad row in the middle: its index is skipped, the order of the rest is kept.
        val r = rows.take(2) + RawStop(null, null, null, null) + rows.drop(2)
        val built = StopIndexFormat.build(r, listOf(RawVariant("040", "5512", listOf(4, 2, 1, 0))))
        assertEquals(listOf(LineVariant("040", "5512", "", listOf("2001", "1002", "1001"))), built.variants)
    }

    @Test fun directionAndHeadsignFromD() {
        val dirs = RawDirs(
            names = listOf("Πειραιάς", "ΑΓ. ΒΑΡΒΑΡΑ", "ΣΥΝΤΑΓΜΑ"),
            perStop = listOf(listOf(90, 0, 1), listOf(null, 2), emptyList(), listOf(12, 99)),
            headsigns = mapOf("040" to mapOf("5512" to 2)),
        )
        val built = StopIndexFormat.build(rows, listOf(RawVariant("040", "5512", listOf(3, 0))), dirs)
        assertEquals(listOf("ΠΕΙΡΑΙΑΣ · ΑΓ. ΒΑΡΒΑΡΑ", "ΣΥΝΤΑΓΜΑ", "", ""), built.stops.map { it.toward })
        assertEquals("ΣΥΝΤΑΓΜΑ", built.variants.single().headsign)
        built.stops.forEach { assertEquals(it, StopIndexFormat.decode(StopIndexFormat.encode(it))) }
    }

    @Test fun linesLabel() {
        assertEquals("", Format.linesLabel(emptyList()))
        assertEquals("1, 2", Format.linesLabel(listOf("1", "2")))
        assertEquals("1, 2, 4, 11", Format.linesLabel(listOf("1", "2", "4", "11")))
        assertEquals("1, 2, 4, 11 +3", Format.linesLabel(listOf("1", "2", "4", "11", "12", "13", "14")))
    }
}
