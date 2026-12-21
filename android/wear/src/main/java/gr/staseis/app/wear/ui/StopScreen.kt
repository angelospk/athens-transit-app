package gr.staseis.app.wear.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.painterResource
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.lazy.transformedHeight
import gr.staseis.app.wear.core.Fav
import gr.staseis.app.wear.core.FavMerge
import gr.staseis.app.wear.core.StopIndexFormat
import gr.staseis.app.wear.data.FavStore
import gr.staseis.app.wear.data.StopIndex
import gr.staseis.app.wear.data.WatchFavStore
import gr.staseis.app.wear.glance.Glance
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import gr.staseis.app.wear.R
import gr.staseis.app.wear.core.Arrival
import gr.staseis.app.wear.core.Format
import gr.staseis.app.wear.core.StopView
import gr.staseis.app.wear.data.ArrivalsRepo
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

private const val STOP_REFRESH_MS = 30_000L

/** The favourite button: not a favourite, added on the watch, from the phone (fixed), or the watch list is full. */
enum class FavState { NONE, WATCH, PHONE, FULL }

/** A line at this stop and where it goes from here («ΣΥΝΤΑΓΜΑ»; empty when unknown). */
data class StopLine(val line: String, val toward: String)

/** What the stop screen offers besides the arrivals: the favourite button and the stop's lines. */
data class StopExtras(val fav: FavState, val lines: List<StopLine>)

@Composable
fun StopScreen(ref: StopRef, openLine: (String) -> Unit) {
    val ctx = LocalContext.current
    val phone by remember { FavStore.flow(ctx) }.collectAsState()
    val watch by remember { WatchFavStore.flow(ctx) }.collectAsState()
    val entries = FavMerge.merge(phone, watch[ref.city].orEmpty(), ref.city)
    val favState = when {
        entries.any { it.fav.id == ref.id && it.fromPhone } -> FavState.PHONE
        entries.any { it.fav.id == ref.id } -> FavState.WATCH
        watch[ref.city].orEmpty().size >= FavMerge.MAX_WATCH -> FavState.FULL
        else -> FavState.NONE
    }
    var lines by remember(ref) { mutableStateOf<List<StopLine>>(emptyList()) }
    var indexName by remember(ref) { mutableStateOf("") }
    LaunchedEffect(ref) {
        val index = StopIndex.index(ctx, ref.city) ?: return@LaunchedEffect
        val stop = index.byId[ref.id] ?: return@LaunchedEffect
        indexName = stop.name
        lines = withContext(Dispatchers.Default) {
            stop.lines.map { l ->
                StopLine(l, lineDirections(index, l, ref.id).filter { ref.id in it.stops }.joinToString(" · ") { it.to })
            }
        }
    }
    val snap by key(ref) { ArrivalsRepo.flow(ref.city, ref.id).collectAsState() }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(ref) {
        withContext(Dispatchers.IO) { ArrivalsRepo.cached(ctx, ref.city, ref.id) }
        // On appear, then every 30 s while resumed; stops in ambient / background.
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                ArrivalsRepo.refresh(ctx, ref.city, ref.id)
                delay(STOP_REFRESH_MS)
            }
        }
    }
    val tick = rememberNowS()
    val s = snap
    // A network response can arrive between ten-second clock ticks.
    val nowS = if ((s?.fetchedAtS ?: 0L) > tick) ArrivalsRepo.nowS() else tick
    val view = StopView.of(s?.data, s?.fetchedAtS, s?.lastFailed == true, s?.decodeFailed == true, nowS)
    val title = ref.name.ifEmpty { s?.data?.name.orEmpty() }.ifEmpty { indexName }.ifEmpty { ref.id }
    StopContent(
        title, view, nowS,
        extras = StopExtras(favState, lines.ifEmpty {
            // No index (yet): the lines of the arrivals.
            s?.data?.arrivals.orEmpty().map { it.line }.distinct().sortedWith(StopIndexFormat.LineOrder).map { StopLine(it, "") }
        }),
        onFav = {
            val changed = when (favState) {
                FavState.NONE -> WatchFavStore.add(ctx, ref.city, Fav(ref.id, title.takeIf { it != ref.id }.orEmpty(), emptyList()))
                FavState.WATCH -> {
                    WatchFavStore.remove(ctx, ref.city, ref.id)
                    true
                }
                FavState.PHONE, FavState.FULL -> false
            }
            if (changed) Glance.favouritesChanged(ctx)
        },
        onLine = openLine,
    )
}

/** [extras] null: the arrivals only (as before #36). */
@Composable
fun StopContent(
    title: String,
    view: StopView,
    nowS: Long,
    extras: StopExtras? = null,
    onFav: () -> Unit = {},
    onLine: (String) -> Unit = {},
) {
    val nowWord = stringResource(R.string.now)
    val noData = stringResource(R.string.no_data)
    val noBus = stringResource(R.string.no_bus)
    val footer = (view as? StopView.Rows)?.let {
        if (it.offline) stringResource(R.string.offline, hhmm(it.updatedAtS)) else stringResource(R.string.updated, hhmm(it.updatedAtS))
    }
    if (extras != null) {
        StopList(title, view, nowS, nowWord, noData, noBus, footer, extras, onFav, onLine)
        return
    }
    when {
        view == StopView.Loading -> {
            StateScreen(title) { StateProgress() }
            return
        }
        view == StopView.NoData -> {
            StateScreen(title) { StateText(noData) }
            return
        }
        view is StopView.Rows && view.rows.isEmpty() -> {
            StateScreen(title) {
                StateText(noBus)
                StateText(footer!!, small = true)
            }
            return
        }
    }
    ListScreen { spec ->
        title(spec, title)
        when (view) {
            StopView.Loading, StopView.NoData -> {}
            is StopView.Rows -> {
                view.rows.forEach { a ->
                    item { ArrivalCard(a, nowS, nowWord, dimmed = view.offline, modifier = Modifier.morphSurface(this, spec)) }
                }
                message(spec, footer!!, small = true)
            }
        }
    }
}

/** Arrivals (or the state), then the favourite button and the stop's lines: one list, so nothing is cut. */
@Composable
private fun StopList(
    title: String,
    view: StopView,
    nowS: Long,
    nowWord: String,
    noData: String,
    noBus: String,
    footer: String?,
    extras: StopExtras,
    onFav: () -> Unit,
    onLine: (String) -> Unit,
) {
    val favLabel = stringResource(
        when (extras.fav) {
            FavState.NONE -> R.string.fav_add
            FavState.WATCH -> R.string.fav_remove
            FavState.PHONE -> R.string.fav_phone
            FavState.FULL -> R.string.fav_full
        },
    )
    val linesHeader = stringResource(R.string.lines)
    val towardFmt = R.string.toward
    ListScreen { spec ->
        title(spec, title)
        when (view) {
            StopView.Loading -> item { StateProgress() }
            StopView.NoData -> message(spec, noData)
            is StopView.Rows -> {
                if (view.rows.isEmpty()) message(spec, noBus)
                view.rows.forEach { a ->
                    item {
                        ArrivalCard(
                            a, nowS, nowWord, dimmed = view.offline,
                            modifier = Modifier.morphSurface(this, spec).clickable { onLine(a.line) },
                        )
                    }
                }
                message(spec, footer!!, small = true)
            }
        }
        item {
            val filled = extras.fav == FavState.WATCH || extras.fav == FavState.PHONE
            Button(
                onClick = onFav,
                enabled = extras.fav == FavState.NONE || extras.fav == FavState.WATCH,
                modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                transformation = SurfaceTransformation(spec),
                colors = ButtonDefaults.filledTonalButtonColors(),
                icon = {
                    Icon(
                        painterResource(if (filled) R.drawable.ic_star else R.drawable.ic_star_outline),
                        contentDescription = null,
                        modifier = Modifier.size(20.dp),
                    )
                },
            ) { Text(favLabel, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
        if (extras.lines.isNotEmpty()) {
            message(spec, linesHeader, small = true)
            extras.lines.forEach { l ->
                item(key = "line/${l.line}") {
                    Button(
                        onClick = { onLine(l.line) },
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                        transformation = SurfaceTransformation(spec),
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        secondaryLabel = if (l.toward.isEmpty()) null else {
                            { Text(stringResource(towardFmt, l.toward), maxLines = 2, overflow = TextOverflow.Ellipsis) }
                        },
                    ) { Text(l.line, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                }
            }
        }
    }
}

/** Line badge and minutes (+ late) on the first line, the headsign below: nothing sits at the side edges. */
@Composable
private fun ArrivalCard(a: Arrival, nowS: Long, nowWord: String, dimmed: Boolean, modifier: Modifier) {
    val late = Format.late(a.delayS)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(MaterialTheme.colorScheme.surfaceContainerLow)
            .padding(horizontal = 14.dp, vertical = 8.dp)
            .alpha(if (dimmed) 0.5f else 1f),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(
                Modifier.clip(RoundedCornerShape(8.dp)).background(BadgeBg).padding(horizontal = 6.dp, vertical = 1.dp)
                    .widthIn(min = 26.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(a.line, color = BadgeFg, fontWeight = FontWeight.ExtraBold, style = MaterialTheme.typography.labelMedium, maxLines = 1)
            }
            Spacer(Modifier.weight(1f))
            Text(
                Format.minutesLabel(a.atS, nowS, nowWord),
                fontWeight = FontWeight.Bold,
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
            )
            if (late != null) {
                Text(Format.lateLabel(a.delayS)!!, color = late.color(), style = MaterialTheme.typography.labelSmall, maxLines = 1)
            }
        }
        if (a.headsign.isNotEmpty()) {
            Text(
                a.headsign,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
