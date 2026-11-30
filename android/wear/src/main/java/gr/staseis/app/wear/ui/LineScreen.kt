package gr.staseis.app.wear.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.transformedHeight
import gr.staseis.app.wear.R
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.Direction
import gr.staseis.app.wear.core.Directions
import gr.staseis.app.wear.core.LineLive
import gr.staseis.app.wear.core.LineLiveFormat
import gr.staseis.app.wear.data.ArrivalsRepo
import gr.staseis.app.wear.data.LineRepo
import gr.staseis.app.wear.data.LoadedIndex
import gr.staseis.app.wear.data.StopIndex
import kotlinx.coroutines.delay

/** One stop on a line: [here] is the stop the screen was opened from; [buses] head to it now. */
data class LineStopRow(val id: String, val name: String, val here: Boolean, val buses: Int)

/** The line's directions; when opened from a stop, each is the route through that stop, if it has one. */
fun lineDirections(index: LoadedIndex, line: String, through: String?): List<Direction> {
    val variants = index.variants[line].orEmpty()
    val all = Directions.of(variants, index.byId::get)
    if (through == null) return all
    val via = Directions.of(variants, index.byId::get, through)
    return all.map { d -> via.firstOrNull { it.variants == d.variants } ?: d }
}

/**
 * A line's stops in order, one direction at a time («→ ΣΥΝΤΑΓΜΑ»), from the local index; the stop it was
 * opened from is marked and brought to the middle. Buses heading to each stop come from
 * `GET {api}/v1/lines/{line}`, while visible only (see [LineRepo]). A stop opens its arrivals.
 */
@Composable
fun LineScreen(city: City, line: String, from: String?, openStop: (StopRef) -> Unit) {
    val ctx = LocalContext.current
    var index by remember { mutableStateOf<LoadedIndex?>(StopIndex.loaded(city)) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(city) {
        if (index == null) {
            index = StopIndex.index(ctx, city)
            failed = index == null
        }
    }
    val dirs = remember(index, line, from) { index?.let { lineDirections(it, line, from) }.orEmpty() }
    var pick by rememberSaveable { mutableIntStateOf(-1) }
    val start = dirs.indexOfFirst { from != null && from in it.stops }.coerceAtLeast(0)
    val dir = dirs.getOrNull(if (pick in dirs.indices) pick else start)

    var live by remember { mutableStateOf<LineLive?>(null) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(city, line, dir != null) {
        if (dir == null) return@LaunchedEffect
        var failures = 0
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                val got = LineRepo.get(city, line)
                if (got != null) {
                    live = got
                    failures = 0
                } else {
                    failures++
                }
                delay(LineRepo.delayS(got, failures, ArrivalsRepo.nowS()) * 1000)
            }
        }
    }

    val title = stringResource(R.string.line_n, line)
    when {
        dir == null && (failed || index != null) -> {
            StateScreen(title) { StateText(stringResource(if (failed) R.string.no_data else R.string.no_line)) }
            return
        }
        dir == null -> {
            StateScreen(title) { StateProgress() }
            return
        }
    }
    val buses = live?.let { LineLiveFormat.busesAt(it, dir!!) }.orEmpty()
    val byId = index!!.byId
    val rows = dir!!.stops.map { id -> LineStopRow(id, byId[id]?.name.orEmpty().ifEmpty { id }, id == from, buses[id] ?: 0) }
    LineContent(
        title = title,
        toward = dir.to,
        rows = rows,
        onOther = if (dirs.size > 1) ({ pick = ((if (pick in dirs.indices) pick else start) + 1) % dirs.size }) else null,
        onStop = { r -> openStop(StopRef(city, r.id, r.name)) },
    )
}

@Composable
fun LineContent(title: String, toward: String, rows: List<LineStopRow>, onOther: (() -> Unit)?, onStop: (LineStopRow) -> Unit) {
    val towardText = stringResource(R.string.toward, toward)
    val other = stringResource(R.string.other_direction)
    val hereWord = stringResource(R.string.here)
    val oneBus = stringResource(R.string.bus_coming)
    val ctx = LocalContext.current
    // Title, direction, toggle, then the stops: the current stop's item index.
    val head = if (onOther != null) 3 else 2
    val here = rows.indexOfFirst { it.here }.takeIf { it >= 0 }?.let { it + head }
    ListScreen(anchor = here) { spec ->
        title(spec, title)
        message(spec, towardText)
        if (onOther != null) item {
            Button(
                onClick = onOther,
                modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                transformation = SurfaceTransformation(spec),
                colors = ButtonDefaults.outlinedButtonColors(),
                border = ButtonDefaults.outlinedButtonBorder(enabled = true),
            ) { Text(other, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
        rows.forEachIndexed { i, r ->
            item(key = "$i/${r.id}") {
                val second = listOfNotNull(
                    hereWord.takeIf { r.here },
                    when {
                        r.buses == 1 -> oneBus
                        r.buses > 1 -> ctx.getString(R.string.buses_coming, r.buses)
                        else -> null
                    },
                ).joinToString(" · ")
                Button(
                    onClick = { onStop(r) },
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                    transformation = SurfaceTransformation(spec),
                    colors = if (r.here) ButtonDefaults.buttonColors() else ButtonDefaults.filledTonalButtonColors(),
                    icon = if (r.buses > 0) {
                        { Icon(painterResource(R.drawable.ic_bus), contentDescription = null, modifier = Modifier.size(20.dp)) }
                    } else null,
                    secondaryLabel = if (second.isEmpty()) null else {
                        { Text(second, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    },
                ) { Text("${i + 1}. ${r.name}", maxLines = 2, overflow = TextOverflow.Ellipsis) }
            }
        }
    }
}
