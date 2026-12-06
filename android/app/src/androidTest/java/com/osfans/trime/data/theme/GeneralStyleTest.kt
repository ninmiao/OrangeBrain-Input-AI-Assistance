// SPDX-FileCopyrightText: 2015 - 2024 Rime community
//
// SPDX-License-Identifier: GPL-3.0-or-later

package com.osfans.trime.data.theme

import androidx.test.platform.app.InstrumentationRegistry
import com.osfans.trime.core.Rime
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.base.DataManager
import com.osfans.trime.data.theme.model.GeneralStyle
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class GeneralStyleTest {
    @Test
    fun readsConfiguredStyle() {
        val style = deployTheme("trime.yaml")
        assertFalse(style.autoCaps)
        assertEquals(listOf("han.ttf"), style.candidateFont)
    }

    @Test
    fun usesDefaultsForInvalidAndMissingStyleValues() {
        val style = deployTheme("incorrect.yaml")
        assertFalse(style.autoCaps)
        assertEquals(0, style.candidateBorder)
        assertTrue(style.candidateFont.isEmpty())
        assertEquals(GeneralStyle.CommentPosition.UNKNOWN, style.commentPosition)
        assertNotNull(style.enterLabel)
        assertEquals("go", style.enterLabel.go)
    }

    private fun deployTheme(fixture: String): GeneralStyle = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().context
        val source = File.createTempFile("theme-test-", ".yaml", DataManager.sharedDataDir)
        val configId = source.nameWithoutExtension
        val deployed = File(DataManager.stagingDir, source.name)
        val session = RimeDaemon.createSession(configId)
        try {
            context.assets.open("theme/$fixture").use { input ->
                source.outputStream().use { output -> input.copyTo(output) }
            }
            session.runOnReady {
                assertTrue("librime could not deploy $fixture", Rime.deployRimeConfigFile(configId, "config_version"))
                assertTrue("librime did not write $fixture", deployed.isFile)
                Theme.decodeByConfigId(configId).generalStyle
            }
        } finally {
            RimeDaemon.destroySession(configId)
            deployed.delete()
            source.delete()
        }
    }
}
