package gr.staseis.app.wear.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.TransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnScope
import gr.staseis.app.wear.R
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.sync.ActiveTrip

/** The city's name in the UI language. */
@Composable
fun cityName(c: City): String = when (c) {
    City.ATHENS -> stringResource(R.string.athens)
    City.THESSALONIKI -> stringResource(R.string.thessaloniki)
    else -> if (LocalConfiguration.current.locales[0].language == "el") c.nameEl else c.nameEn
}

/**
 * The menu, as on watchOS: active trip (when running), favourites (a star), search (a magnifier),
 * nearby (a location arrow), then the city. A list, so it scrolls on small screens and large font scales.
 */
@Composable
fun HomeScreen(
    city: City,
    activeTrip: ActiveTrip? = null,
    onTrip: () -> Unit = {},
    onFavs: () -> Unit,
    onSearch: () -> Unit,
    onNearby: () -> Unit,
    onCity: () -> Unit,
) {
    // On a small screen at a large font scale the icon would squeeze «Αγαπημένα» into a mid-word break.
    val icons = LocalDensity.current.fontScale <= 1.1f || LocalConfiguration.current.screenWidthDp >= 210
    val title = stringResource(R.string.app_name)
    val cityLabel = "${stringResource(R.string.city)} · ${cityName(city)}"
    val tripLabel = activeTrip?.let { trip ->
        val leg = trip.currentLeg
        val base = when {
            leg?.line != null && leg.to != null -> "${leg.line} → ${leg.to}"
            leg?.to != null -> leg.to
            leg?.line != null -> leg.line
            trip.offline || trip.estimated -> stringResource(R.string.trip_estimated)
            else -> stringResource(R.string.trip_active)
        }
        if (trip.offline || trip.estimated) "$base · ${stringResource(R.string.trip_estimate_short)}" else base
    }
    ListScreen { spec ->
        title(spec, title)
        if (tripLabel != null) {
            item(key = "active_trip") {
                Button(
                    onClick = onTrip,
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                    transformation = SurfaceTransformation(spec),
                    colors = ButtonDefaults.filledTonalButtonColors(),
                ) { Text(tripLabel, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            }
        }
        homeRow(spec, R.drawable.ic_star.takeIf { icons }, R.string.favourites, onFavs)
        homeRow(spec, R.drawable.ic_search.takeIf { icons }, R.string.search, onSearch)
        homeRow(spec, R.drawable.ic_near.takeIf { icons }, R.string.nearby, onNearby)
        item {
            Button(
                onClick = onCity,
                modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                transformation = SurfaceTransformation(spec),
                colors = ButtonDefaults.filledTonalButtonColors(),
            ) { Text(cityLabel, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
    }
}

private fun TransformingLazyColumnScope.homeRow(spec: TransformationSpec, @DrawableRes icon: Int?, label: Int, onClick: () -> Unit) = item {
    Button(
        onClick = onClick,
        modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
        transformation = SurfaceTransformation(spec),
        icon = icon?.let { { Icon(painterResource(it), contentDescription = null, modifier = Modifier.size(22.dp)) } },
    ) { Text(stringResource(label), maxLines = 2, overflow = TextOverflow.Ellipsis) }
}

/** Every city; the current one is marked. */
@Composable
fun CityScreen(current: City, onPick: (City) -> Unit) {
    val title = stringResource(R.string.city)
    ListScreen { spec ->
        title(spec, title)
        City.entries.forEach { c ->
            item(key = c.key) {
                val name = cityName(c)
                Button(
                    onClick = { onPick(c) },
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                    transformation = SurfaceTransformation(spec),
                    colors = if (c == current) ButtonDefaults.buttonColors() else ButtonDefaults.filledTonalButtonColors(),
                ) { Text(if (c == current) "✓ $name" else name, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            }
        }
    }
}
