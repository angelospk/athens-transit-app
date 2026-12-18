package gr.staseis.app

import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability

/** What Play asks the app to recover when it returns to the foreground (launch or resume). */
object UpdateRecovery {
    enum class Action { NONE, RESUME_IMMEDIATE, FLEXIBLE_DOWNLOADED }

    fun action(updateAvailability: Int, installStatus: Int, immediateAllowed: Boolean): Action = when {
        updateAvailability == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS && immediateAllowed -> Action.RESUME_IMMEDIATE
        installStatus == InstallStatus.DOWNLOADED -> Action.FLEXIBLE_DOWNLOADED
        else -> Action.NONE
    }

    /** One automatic immediate-update resume at a time, across launch and resume checks. */
    class ImmediateRecoveryGate {
        private var inFlight = false

        fun tryStart(): Boolean {
            if (inFlight) return false
            inFlight = true
            return true
        }

        fun finish() {
            inFlight = false
        }
    }
}
