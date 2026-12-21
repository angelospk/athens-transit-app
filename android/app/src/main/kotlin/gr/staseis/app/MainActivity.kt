package gr.staseis.app

import android.content.Intent
import android.os.Bundle
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // #65: a staseis.gr link (lib/data/links.dart). The one that started the app waits here for "takeLink"; one
    // that comes while the app runs goes to the Dart side as "link" (and waits here if no one listens yet).
    private var links: MethodChannel? = null
    private var pendingLink: String? = null
    // A place shared from a map app (the share sheet's text and subject, or a geo: link): as a link, with
    // "takeShare" and "share" (lib/data/links.dart).
    private var pendingShare: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Not again for a recreated activity, nor for a start from the recent apps (it carries the old intent).
        if (savedInstanceState == null && (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) {
            pendingLink = linkOf(intent)
            pendingShare = shareOf(intent)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        shareOf(intent)?.let { share ->
            pendingShare = share
            links?.invokeMethod("share", share, object : MethodChannel.Result {
                override fun success(result: Any?) { if (pendingShare === share) pendingShare = null }
                override fun error(code: String, message: String?, details: Any?) {}
                override fun notImplemented() {}
            })
            return
        }
        val url = linkOf(intent) ?: return
        pendingLink = url
        links?.invokeMethod("link", url, object : MethodChannel.Result {
            override fun success(result: Any?) { if (pendingLink == url) pendingLink = null }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {} // the Dart side is not listening yet: it takes it at its start
        })
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        links = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gr.staseis.app/links").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeLink" -> { result.success(pendingLink); pendingLink = null }
                    "takeShare" -> { result.success(pendingShare); pendingShare = null }
                    else -> result.notImplemented()
                }
            }
        }
        // The favourite stops for the Wear OS app (lib/background/watch_sync.dart, docs/WATCH.md): one
        // DataItem the watch reads at start and listens to. Without Google Play services it fails quietly.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gr.staseis.app/watch").setMethodCallHandler { call, result ->
            if (call.method != "sync") return@setMethodCallHandler result.notImplemented()
            val json = call.arguments as? String
            if (json == null || json.length > 16_000) return@setMethodCallHandler result.error("bad", "payload", null)
            try {
                val req = PutDataMapRequest.create(WATCH_FAVS_PATH).apply { dataMap.putString("json", json) }
                    .asPutDataRequest().setUrgent()
                Wearable.getDataClient(this).putDataItem(req)
                    .addOnSuccessListener { result.success(null) }
                    .addOnFailureListener { result.error("unavailable", "Wear Data Layer", null) }
            } catch (e: Exception) {
                result.error("unavailable", "Wear Data Layer", null)
            }
        }
    }

    companion object {
        const val WATCH_FAVS_PATH = "/staseis/favs"

        /// The https link of a VIEW intent (the manifest lets in only staseis.gr's app pages); null for any other.
        fun linkOf(intent: Intent?): String? {
            if (intent?.action != Intent.ACTION_VIEW) return null
            val url = intent.dataString ?: return null
            return if (url.startsWith("https://")) url else null
        }

        /// A shared text (ACTION_SEND text/plain) or a geo: link (ACTION_VIEW) as {text, subject}; null for any
        /// other intent. The text is capped: it comes from any app.
        fun shareOf(intent: Intent?): Map<String, String?>? {
            val text = when (intent?.action) {
                Intent.ACTION_SEND -> if (intent.type?.startsWith("text/") == true) intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() else null
                Intent.ACTION_VIEW -> intent.dataString?.takeIf { it.startsWith("geo:", ignoreCase = true) }
                else -> null
            }
            if (text.isNullOrBlank() || text.length > 4000) return null
            val subject = if (intent?.action == Intent.ACTION_SEND) intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString()?.take(500) else null
            return mapOf("text" to text, "subject" to subject)
        }
    }
}
