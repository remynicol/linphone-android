package org.linphone.core

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.linphone.LinphoneApplication.Companion.coreContext
import java.io.File
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
class CallRecordingPreferencesTest {
    @Test
    fun separateChannelsDefaultOffAndPersistIndependentlyOfAutomaticRecording() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val file = File.createTempFile("call-recording-", ".rc", context.cacheDir)
        try {
            lateinit var preferences: CorePreferences
            instrumentation.runOnMainSync { preferences = CorePreferences(context) }
            val verify = FutureTask {
                val factory = Factory.instance()
                val config = factory.createConfigWithFactory(file.absolutePath, null)
                preferences.config = config

                assertFalse(preferences.callRecordingSeparateChannels)
                preferences.automaticallyStartCallRecording = true
                preferences.callRecordingSeparateChannels = true
                assertTrue(preferences.automaticallyStartCallRecording)
                preferences.automaticallyStartCallRecording = false
                assertTrue(preferences.callRecordingSeparateChannels)
                assertEquals(0, config.sync())

                val reloaded = factory.createConfigWithFactory(file.absolutePath, null)
                assertTrue(reloaded.getBool("sound", "recording_separate_channels", false))
                assertFalse(reloaded.getBool("app", "auto_start_call_record", true))
            }
            coreContext.postOnCoreThread { verify.run() }
            verify.get(15, TimeUnit.SECONDS)
        } finally {
            file.delete()
        }
    }
}
