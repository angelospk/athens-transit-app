package gr.staseis.app.wear.core

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

/** Every city of the phone (lib/core/city.dart) is in the Wear model with the same API base, stop index and box. */
class CityListTest {
    private val src = File("../../lib/core/city.dart").readText()
    private val num = """(-?\d+(?:\.\d+)?)"""
    private val citybus = Regex(
        """City\.citybus\('(\w+)', '(\w+)', '[^']+', '[^']+', '[^']+', $num, $num, $num, $num, $num, $num, $num, Service""",
    )

    @Test fun everyCitybusCityIsThere() {
        val found = citybus.findAll(src).toList()
        assertEquals("City.citybus entries in city.dart", Regex("""static const \w+ = City\.citybus\(""").findAll(src).count(), found.size)
        for (m in found) {
            val (slug, code) = m.destructured
            val c = City.fromKey(slug)
            assertNotNull("$slug is not in the Wear model", c)
            assertEquals(slug, "https://staseis-rt.haroldpoi.dev/$code", c!!.api)
            assertEquals(slug, "https://staseis.gr/trips-$slug.json", c.stopIndexUrl)
            assertEquals(slug, m.groupValues[3].toDouble(), c.lon, 0.0)
            assertEquals(slug, m.groupValues[4].toDouble(), c.lat, 0.0)
            assertEquals(slug, m.groupValues[6].toDouble(), c.south, 0.0)
            assertEquals(slug, m.groupValues[7].toDouble(), c.west, 0.0)
            assertEquals(slug, m.groupValues[8].toDouble(), c.north, 0.0)
            assertEquals(slug, m.groupValues[9].toDouble(), c.east, 0.0)
        }
    }

    @Test fun athensAndThessalonikiAndTheCount() {
        assertEquals("https://transit.haroldpoi.dev", City.ATHENS.api)
        assertEquals("https://transit-thess.haroldpoi.dev", City.THESSALONIKI.api)
        assertEquals(Regex("""static const \w+ = City(\.citybus)?\(""").findAll(src).count(), City.entries.size)
        assertEquals(30, City.entries.size)
    }
}
