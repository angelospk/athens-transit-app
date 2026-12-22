package gr.staseis.app.wear.ui

import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.navigation.NavType
import androidx.navigation.navArgument
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.Payload
import gr.staseis.app.wear.data.CityStore
import gr.staseis.app.wear.glance.Glance
import gr.staseis.app.wear.sync.TripSync
import kotlinx.coroutines.flow.MutableStateFlow

private fun stopRoute(s: StopRef) = "stop/${s.city.key}/${s.id}?name=${Uri.encode(s.name)}"
private fun lineRoute(city: City, line: String, from: String?) =
    "line/${city.key}/${Uri.encode(line)}" + (from?.let { "?from=$it" } ?: "")

@Composable
fun StaseisApp(deepLink: MutableStateFlow<Target?>) {
    val ctx = LocalContext.current
    val nav = rememberSwipeDismissableNavController()
    val link by deepLink.collectAsState()
    val city by remember { CityStore.flow(ctx) }.collectAsState(initial = remember { CityStore.current(ctx) })
    val activeTrip by remember { TripSync.flow(ctx) }.collectAsState()
    LaunchedEffect(link) {
        val route = when (val t = link) {
            null -> null
            Target.Favourites -> "favs"
            Target.Nearby -> "nearby"
            Target.Search -> "search"
            is Target.Stop -> stopRoute(t.ref)
        }
        if (route != null) {
            nav.navigate(route) { launchSingleTop = true }
            deepLink.value = null
        }
    }
    val open: (StopRef) -> Unit = { nav.navigate(stopRoute(it)) }
    StaseisTheme {
        AppScaffold {
            SwipeDismissableNavHost(navController = nav, startDestination = "home") {
                composable("home") {
                    HomeScreen(
                        city,
                        activeTrip = activeTrip,
                        onTrip = { nav.navigate("trip") },
                        onFavs = { nav.navigate("favs") },
                        onSearch = { nav.navigate("search") },
                        onNearby = { nav.navigate("nearby") },
                        onCity = { nav.navigate("city") },
                    )
                }
                composable("trip") {
                    ActiveTripScreen(activeTrip)
                }
                composable("favs") {
                    FavouritesScreen(open, onSearch = { nav.navigate("search") }, onNearby = { nav.navigate("nearby") })
                }
                composable("nearby") { NearbyScreen(open) }
                composable("search") {
                    SearchScreen(city, openStop = open, openLine = { nav.navigate(lineRoute(city, it, null)) })
                }
                composable("city") {
                    CityScreen(city) {
                        if (it != city) {
                            CityStore.setManual(ctx, it)
                            Glance.favouritesChanged(ctx)
                        }
                        nav.popBackStack()
                    }
                }
                composable(
                    "stop/{city}/{id}?name={name}",
                    arguments = listOf(
                        navArgument("city") { type = NavType.StringType },
                        navArgument("id") { type = NavType.StringType },
                        navArgument("name") { type = NavType.StringType; defaultValue = "" },
                    ),
                ) { entry ->
                    val a = entry.arguments
                    val c = City.fromKey(a?.getString("city"))
                    val id = a?.getString("id")?.takeIf { Payload.ID_RE.matches(it) }
                    if (c != null && id != null) {
                        StopScreen(StopRef(c, id, a.getString("name").orEmpty().take(Payload.MAX_NAME))) { line ->
                            nav.navigate(lineRoute(c, line, id))
                        }
                    } else {
                        MessageScreen(gr.staseis.app.wear.R.string.no_data)
                    }
                }
                composable(
                    "line/{city}/{line}?from={from}",
                    arguments = listOf(
                        navArgument("city") { type = NavType.StringType },
                        navArgument("line") { type = NavType.StringType },
                        navArgument("from") { type = NavType.StringType; nullable = true; defaultValue = null },
                    ),
                ) { entry ->
                    val a = entry.arguments
                    val c = City.fromKey(a?.getString("city"))
                    val line = a?.getString("line")?.takeIf { Payload.LINE_RE.matches(it) }
                    val from = a?.getString("from")?.takeIf { Payload.ID_RE.matches(it) }
                    if (c != null && line != null) {
                        LineScreen(c, line, from, open)
                    } else {
                        MessageScreen(gr.staseis.app.wear.R.string.no_line)
                    }
                }
            }
        }
    }
}
