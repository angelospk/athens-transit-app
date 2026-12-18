package gr.staseis.app.wear.ui

import android.app.Activity
import android.app.RemoteInput
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.transformedHeight
import androidx.wear.input.RemoteInputIntentHelper
import gr.staseis.app.wear.R
import gr.staseis.app.wear.core.City
import gr.staseis.app.wear.core.Format
import gr.staseis.app.wear.core.IndexStop
import gr.staseis.app.wear.core.Search
import gr.staseis.app.wear.data.StopIndex
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private const val INPUT_KEY = "q"
private const val MAX_QUERY = 40

sealed interface SearchState {
    /** Nothing typed yet. */
    data object Empty : SearchState
    data object Loading : SearchState
    data object NoIndex : SearchState
    data object TooShort : SearchState
    data class Results(val lines: List<String>, val stops: List<IndexStop>) : SearchState
}

/**
 * Search a stop by name (Greek, or Greeklish: «syntagma») or a line by number, in the local stop index of
 * the watch's city. Nothing leaves the watch. The query comes from the system input (keyboard, voice).
 */
@Composable
fun SearchScreen(city: City, openStop: (StopRef) -> Unit, openLine: (String) -> Unit) {
    val ctx = LocalContext.current
    var query by rememberSaveable { mutableStateOf("") }
    var asked by rememberSaveable { mutableStateOf(false) }
    var state by remember { mutableStateOf<SearchState>(SearchState.Empty) }
    var retry by remember { mutableIntStateOf(0) }
    val hint = stringResource(R.string.search_hint)
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        if (r.resultCode != Activity.RESULT_OK) return@rememberLauncherForActivityResult
        val text = r.data?.let { RemoteInput.getResultsFromIntent(it) }?.getCharSequence(INPUT_KEY)?.toString()
        if (text != null) query = text.replace(Regex("\\s+"), " ").trim().take(MAX_QUERY)
    }
    val ask = {
        val intent = RemoteInputIntentHelper.createActionRemoteInputIntent()
        RemoteInputIntentHelper.putRemoteInputsExtra(intent, listOf(RemoteInput.Builder(INPUT_KEY).setLabel(hint).build()))
        try {
            launcher.launch(intent)
        } catch (_: Exception) {
        }
    }
    // The keyboard opens at once the first time; back from it leaves the screen with its button.
    LaunchedEffect(Unit) {
        if (!asked) {
            asked = true
            ask()
        }
    }
    LaunchedEffect(query, city, retry) {
        if (query.isEmpty()) {
            state = SearchState.Empty
            return@LaunchedEffect
        }
        state = SearchState.Loading
        val index = StopIndex.index(ctx, city)
        state = when {
            index == null -> SearchState.NoIndex
            else -> withContext(Dispatchers.Default) {
                val lines = Search.lineHits(index.variants.keys, query)
                val stops = Search.stopHits(index.stops, query)
                if (lines.isEmpty() && stops.isEmpty() && Search.fold(query).length < 2) SearchState.TooShort
                else SearchState.Results(lines, stops)
            }
        }
    }
    SearchContent(query, state, onAsk = ask, onRetry = { retry++ }, onStop = { openStop(StopRef(city, it.id, it.name)) }, onLine = openLine)
}

@Composable
fun SearchContent(
    query: String,
    state: SearchState,
    onAsk: () -> Unit,
    onRetry: () -> Unit,
    onStop: (IndexStop) -> Unit,
    onLine: (String) -> Unit,
) {
    val header = if (query.isEmpty()) stringResource(R.string.search) else "«$query»"
    val again = stringResource(if (query.isEmpty()) R.string.search_hint else R.string.search_again)
    val lineWord = R.string.line_n
    val noResults = stringResource(R.string.no_results)
    val tooShort = stringResource(R.string.search_short)
    val noData = stringResource(R.string.no_data)
    val retry = stringResource(R.string.retry)
    val towardFmt = R.string.toward
    ListScreen { spec ->
        title(spec, header)
        item {
            Button(
                onClick = onAsk,
                modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                transformation = SurfaceTransformation(spec),
                icon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null, modifier = Modifier.size(22.dp)) },
            ) { Text(again, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
        when (state) {
            SearchState.Empty -> {}
            SearchState.Loading -> item { StateProgress() }
            SearchState.NoIndex -> {
                message(spec, noData)
                item {
                    Button(
                        onClick = onRetry,
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                        transformation = SurfaceTransformation(spec),
                        colors = ButtonDefaults.filledTonalButtonColors(),
                    ) { Text(retry, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                }
            }
            SearchState.TooShort -> message(spec, tooShort)
            is SearchState.Results -> {
                if (state.lines.isEmpty() && state.stops.isEmpty()) message(spec, noResults)
                state.lines.forEach { line ->
                    item(key = "l$line") {
                        Button(
                            onClick = { onLine(line) },
                            modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                            transformation = SurfaceTransformation(spec),
                            colors = ButtonDefaults.filledTonalButtonColors(),
                            icon = { Icon(painterResource(R.drawable.ic_bus), contentDescription = null, modifier = Modifier.size(20.dp)) },
                        ) { Text(stringResource(lineWord, line), maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    }
                }
                state.stops.forEach { s ->
                    item(key = "s${s.id}") {
                        val second = listOf(
                            s.toward.takeIf { it.isNotEmpty() }?.let { stringResource(towardFmt, it) },
                            Format.linesLabel(s.lines).takeIf { it.isNotEmpty() },
                        ).filterNotNull().joinToString(" · ")
                        Button(
                            onClick = { onStop(s) },
                            modifier = Modifier.fillMaxWidth().transformedHeight(this, spec),
                            transformation = SurfaceTransformation(spec),
                            colors = ButtonDefaults.filledTonalButtonColors(),
                            secondaryLabel = if (second.isEmpty()) null else {
                                { Text(second, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                            },
                        ) { Text(s.name.ifEmpty { s.id }, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                    }
                }
            }
        }
    }
}
