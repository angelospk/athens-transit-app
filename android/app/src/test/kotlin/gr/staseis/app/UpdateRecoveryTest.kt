package gr.staseis.app

import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import org.junit.Assert.assertEquals
import org.junit.Test

class UpdateRecoveryTest {
    @Test
    fun interruptedImmediateUpdateResumesWhenImmediateIsAllowed() {
        assertEquals(
            UpdateRecovery.Action.RESUME_IMMEDIATE,
            UpdateRecovery.action(UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS, InstallStatus.DOWNLOADING, true),
        )
    }

    @Test
    fun interruptedImmediateUpdateDoesNotResumeWhenImmediateIsNotAllowed() {
        assertEquals(
            UpdateRecovery.Action.NONE,
            UpdateRecovery.action(UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS, InstallStatus.DOWNLOADING, false),
        )
    }

    @Test
    fun downloadedFlexibleUpdateRequestsCompletion() {
        assertEquals(
            UpdateRecovery.Action.FLEXIBLE_DOWNLOADED,
            UpdateRecovery.action(UpdateAvailability.UPDATE_AVAILABLE, InstallStatus.DOWNLOADED, true),
        )
    }

    @Test
    fun ordinaryUpdateDoesNotRecover() {
        assertEquals(
            UpdateRecovery.Action.NONE,
            UpdateRecovery.action(UpdateAvailability.UPDATE_AVAILABLE, InstallStatus.PENDING, true),
        )
    }

    @Test
    fun concurrentLaunchAndResumeRecoveryStartsOnlyOneFlow() {
        val gate = UpdateRecovery.ImmediateRecoveryGate()
        assertEquals(true, gate.tryStart())
        assertEquals(false, gate.tryStart())
        gate.finish()
        assertEquals(true, gate.tryStart())
    }

    @Test
    fun failedRecoveryStartAllowsRetry() {
        val gate = UpdateRecovery.ImmediateRecoveryGate()
        assertEquals(true, gate.tryStart())
        gate.finish()
        assertEquals(true, gate.tryStart())
    }
}
