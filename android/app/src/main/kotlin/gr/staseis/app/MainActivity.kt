package gr.staseis.app

import android.app.Activity
import android.content.Intent
import android.content.IntentSender
import android.os.Bundle
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.ActivityResult as PlayActivityResult
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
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
    // The launch update prompt (lib/platform/app_update_platform.dart): Play In-App Updates owns the flow and
    // the activity result; one request can wait at a time.
    private var updateChannel: MethodChannel? = null
    private var appUpdateManager: AppUpdateManager? = null
    private var pendingUpdateResult: MethodChannel.Result? = null
    private var dartUpdateReady = false
    private var pendingFlexibleDownloaded = false
    private val immediateRecovery = UpdateRecovery.ImmediateRecoveryGate()
    private val updateListener = InstallStateUpdatedListener { state ->
        if (state.installStatus() == InstallStatus.DOWNLOADED) notifyFlexibleDownloaded()
    }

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
            if (call.method != "sync" && call.method != "syncTrip") return@setMethodCallHandler result.notImplemented()
            val json = call.arguments as? String
            if (json == null || json.toByteArray(Charsets.UTF_8).size > WATCH_MAX_PAYLOAD_BYTES) {
                return@setMethodCallHandler result.error("bad", "payload", null)
            }
            try {
                val path = if (call.method == "syncTrip") WATCH_TRIP_PATH else WATCH_FAVS_PATH
                val req = PutDataMapRequest.create(path).apply { dataMap.putString("json", json) }
                    .asPutDataRequest().setUrgent()
                Wearable.getDataClient(this).putDataItem(req)
                    .addOnSuccessListener { result.success(null) }
                    .addOnFailureListener { result.success(null) } // no watch or no Play services: nothing to do
            } catch (e: Exception) {
                result.success(null)
            }
        }
        // The launch update prompt: Play In-App Updates availability and the immediate/flexible flows.
        val manager = AppUpdateManagerFactory.create(applicationContext)
        appUpdateManager = manager
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gr.staseis.app/update")
        updateChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPlayUpdate" -> {
                    dartUpdateReady = true
                    manager.appUpdateInfo
                        .addOnSuccessListener { info ->
                            val downloaded = info.installStatus() == InstallStatus.DOWNLOADED
                            if (UpdateRecovery.action(info.updateAvailability(), info.installStatus(), info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)) == UpdateRecovery.Action.RESUME_IMMEDIATE) {
                                resumeImmediateUpdate(manager, info)
                            }
                            val deliverFlexible = pendingFlexibleDownloaded || downloaded
                            pendingFlexibleDownloaded = false
                            result.success(mapOf(
                                "updateAvailable" to (info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE),
                                "availableVersionCode" to info.availableVersionCode(),
                                "immediateAllowed" to info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE),
                                "flexibleAllowed" to info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
                                "downloaded" to downloaded,
                            ))
                            if (deliverFlexible) updateChannel?.invokeMethod("flexibleDownloaded", null)
                        }
                        .addOnFailureListener { result.success(null) }
                }
                "startImmediateUpdate" -> startUpdateFlow(manager, AppUpdateType.IMMEDIATE, result)
                "startFlexibleUpdate" -> startUpdateFlow(manager, AppUpdateType.FLEXIBLE, result)
                "completeFlexibleUpdate" -> manager.completeUpdate()
                    .addOnSuccessListener { result.success("ok") }
                    .addOnFailureListener { result.success("failed") }
                else -> result.notImplemented()
            }
        }
        manager.registerListener(updateListener)
    }

    private fun notifyFlexibleDownloaded() {
        if (dartUpdateReady) {
            pendingFlexibleDownloaded = false
            updateChannel?.invokeMethod("flexibleDownloaded", null)
        } else {
            pendingFlexibleDownloaded = true
        }
    }

    private fun resumeImmediateUpdate(manager: AppUpdateManager, info: AppUpdateInfo) {
        if (pendingUpdateResult != null || !info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)) return
        if (!immediateRecovery.tryStart()) return
        try {
            if (!manager.startUpdateFlowForResult(info, this, AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE), UPDATE_REQUEST_CODE)) {
                immediateRecovery.finish()
            }
        } catch (_: Exception) {
            immediateRecovery.finish() // A resume that Play cannot start now is retried on the next foreground check.
        }
    }

    private fun checkUpdateState() {
        val manager = appUpdateManager ?: return
        manager.appUpdateInfo.addOnSuccessListener { info ->
            when (UpdateRecovery.action(info.updateAvailability(), info.installStatus(), info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE))) {
                UpdateRecovery.Action.RESUME_IMMEDIATE -> resumeImmediateUpdate(manager, info)
                UpdateRecovery.Action.FLEXIBLE_DOWNLOADED -> notifyFlexibleDownloaded()
                UpdateRecovery.Action.NONE -> {}
            }
        }
    }

    override fun onResume() {
        super.onResume()
        checkUpdateState()
    }

    private fun startUpdateFlow(manager: AppUpdateManager, type: Int, result: MethodChannel.Result) {
        if (pendingUpdateResult != null) {
            result.success("failed")
            return
        }
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE || !info.isUpdateTypeAllowed(type)) {
                    result.success("failed")
                    return@addOnSuccessListener
                }
                pendingUpdateResult = result
                try {
                    val started = manager.startUpdateFlowForResult(
                        info,
                        this,
                        AppUpdateOptions.defaultOptions(type),
                        UPDATE_REQUEST_CODE,
                    )
                    if (!started) {
                        pendingUpdateResult = null
                        result.success("failed")
                    }
                } catch (e: IntentSender.SendIntentException) {
                    pendingUpdateResult = null
                    result.success("failed")
                } catch (e: Exception) {
                    pendingUpdateResult = null
                    result.success("failed")
                }
            }
            .addOnFailureListener { result.success("failed") }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != UPDATE_REQUEST_CODE) return
        immediateRecovery.finish()
        val result = pendingUpdateResult ?: return
        pendingUpdateResult = null
        val value = when (resultCode) {
            Activity.RESULT_OK -> "ok"
            Activity.RESULT_CANCELED -> "canceled"
            PlayActivityResult.RESULT_IN_APP_UPDATE_FAILED -> "failed"
            else -> "failed"
        }
        result.success(value)
    }

    override fun onDestroy() {
        appUpdateManager?.unregisterListener(updateListener)
        updateChannel?.setMethodCallHandler(null)
        pendingUpdateResult = null
        dartUpdateReady = false
        immediateRecovery.finish()
        super.onDestroy()
    }

    companion object {
        const val WATCH_FAVS_PATH = "/staseis/favs"
        const val WATCH_TRIP_PATH = "/staseis/trip"
        const val WATCH_MAX_PAYLOAD_BYTES = 16_000
        const val UPDATE_REQUEST_CODE = 1001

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
