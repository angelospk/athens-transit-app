package gr.staseis.app.wear.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import gr.staseis.app.wear.R
import gr.staseis.app.wear.sync.ActiveTrip
import gr.staseis.app.wear.sync.TripPoint

/** Displays the phone-synced active trip with offline local ETA countdown and schematic route. */
@Composable
fun ActiveTripScreen(trip: ActiveTrip?) {
    if (trip == null || trip.isCleared) {
        StateScreen(stringResource(R.string.trip_title)) {
            StateText(stringResource(R.string.trip_none))
        }
        return
    }
    val nowS = rememberNowS(everyMs = 1_000)
    val leg = trip.currentLeg
    val estimated = trip.offline || trip.estimated
    val targetAt = leg?.arriveAt ?: leg?.departAt
    val etaLabel = targetAt?.let { at ->
        val leftS = (at - nowS).coerceAtLeast(0L)
        val minText = if (leftS < 45) stringResource(R.string.now) else "${(leftS + 30) / 60}′"
        if (estimated) "~$minText" else minText
    }
    val title = stringResource(R.string.trip_title)
    val status = if (estimated) {
        stringResource(R.string.trip_status_estimated)
    } else {
        stringResource(R.string.trip_status_live)
    }
    val routeSummary = stringResource(R.string.trip_summary, trip.legs.size, trip.polyline.size)

    ListScreen { spec ->
        title(spec, title)
        item(key = "status") {
            Text(
                text = status,
                color = if (estimated) Amber else Tones.muted,
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (leg != null) {
            item(key = "leg") {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Tones.card)
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                ) {
                    val heading = when {
                        leg.line != null && leg.to != null -> "${leg.line} → ${leg.to}"
                        leg.to != null -> leg.to
                        leg.line != null -> leg.line
                        else -> leg.mode
                    }
                    Text(
                        text = heading,
                        color = Tones.ink,
                        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (etaLabel != null) {
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = etaLabel,
                            color = if (estimated) Amber else Tones.accentLight,
                            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                            maxLines = 1,
                        )
                    }
                    if (!leg.from.isNullOrEmpty() && leg.from != leg.to) {
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = leg.from,
                            color = Tones.muted,
                            style = MaterialTheme.typography.bodySmall,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
        if (trip.polyline.size > 1) {
            item(key = "map") {
                TripPolylineCanvas(
                    points = trip.polyline,
                    progress = trip.progress,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(92.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Tones.card)
                        .padding(10.dp),
                )
            }
        }
        item(key = "summary") {
            Text(
                text = routeSummary,
                color = Tones.muted,
                style = MaterialTheme.typography.bodySmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun TripPolylineCanvas(
    points: List<TripPoint>,
    progress: Double?,
    modifier: Modifier = Modifier,
) {
    val valid = points.filter { it.lat.isFinite() && it.lon.isFinite() }
    if (valid.size < 2) return
    val minLat = valid.minOf { it.lat }
    val maxLat = valid.maxOf { it.lat }
    val minLon = valid.minOf { it.lon }
    val maxLon = valid.maxOf { it.lon }
    val latSpan = (maxLat - minLat).coerceAtLeast(0.00001)
    val lonSpan = (maxLon - minLon).coerceAtLeast(0.00001)

    Canvas(modifier = modifier) {
        val path = Path()
        val coords = valid.map { pt ->
            val x = ((pt.lon - minLon) / lonSpan).toFloat() * size.width
            val y = ((maxLat - pt.lat) / latSpan).toFloat() * size.height
            Offset(x, y)
        }
        coords.forEachIndexed { index, offset ->
            if (index == 0) path.moveTo(offset.x, offset.y) else path.lineTo(offset.x, offset.y)
        }
        drawPath(
            path = path,
            color = Tones.accentLight,
            style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
        drawCircle(color = Tones.ink, radius = 3.5.dp.toPx(), center = coords.first())
        drawCircle(color = Tones.accent, radius = 4.5.dp.toPx(), center = coords.last())
        if (progress != null && progress.isFinite()) {
            val idx = (progress.coerceIn(0.0, 1.0) * coords.lastIndex).toInt().coerceIn(0, coords.lastIndex)
            drawCircle(color = Amber, radius = 5.dp.toPx(), center = coords[idx])
        }
    }
}
