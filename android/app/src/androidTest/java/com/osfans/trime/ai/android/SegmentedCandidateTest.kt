package com.osfans.trime.ai.android

import androidx.test.platform.app.InstrumentationRegistry
import com.osfans.trime.daemon.RimeDaemon
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class SegmentedCandidateTest {
    @Test fun typoAlternativesKeepHomophonesAndSelectByActualIndex() = runBlocking {
        val session = RimeDaemon.createSession("typing-choice-test")
        val previous = session.runOnReady { selectedSchemaId() }
        val ascii = session.runOnReady { getRuntimeOption("ascii_mode") }
        try {
            session.runOnReady {
                clearComposition()
                if (previous.isBlank()) deploy()
                check(selectSchema("orangecell_wanxiang"))
                setRuntimeOption("ascii_mode", false)
                for (input in listOf("xiangyu", "xiagnyu", "xianhyu", "xiagyu", "xianggyu")) {
                    clearComposition()
                    for (letter in input) processKey(letter.code)
                    val words = getCandidates(0, 10).map { it.text }
                    assertEquals(input, rawInputCached)
                    assertEquals(input, 10, words.distinct().size)
                    assertTrue(input, words.containsAll(listOf("相遇", "项羽", "镶玉")))
                    assertTrue(selectCandidate(if (input == "xiangyu") 9 else words.indexOf("镶玉")))
                    assertTrue(rawInputCached.isEmpty())
                }
                for (letter in "ujede") processKey(letter.code)
                val corrected = getCandidates(0, 10).map { it.text }
                assertEquals(10, corrected.distinct().size)
                assertEquals("觉得", corrected.first())
                val prefix = corrected.indexOfFirst { it.length == 1 }
                assertTrue(prefix >= 0 && selectCandidate(prefix))
                assertTrue(rawInputCached.endsWith("de"))
                clearComposition()
                for (letter in "shi") processKey(letter.code)
                assertTrue(getCandidates(48, 10).isNotEmpty())
            }
        } finally {
            session.runOnReady {
                clearComposition()
                if (previous.isNotBlank()) selectSchema(previous)
                setRuntimeOption("ascii_mode", ascii)
            }
            RimeDaemon.destroySession("typing-choice-test")
        }
    }

    @Test fun selectingPrefixPreservesTheRestOfTheComposition()=runBlocking {
        val store=AiStore.get(InstrumentationRegistry.getInstrumentation().targetContext)
        val old=store.config
        val session=RimeDaemon.createSession("segmented-candidate-test")
        try {
            store.update { it.copy(enabled=false) }
            session.runOnReady {clearComposition();selectSchema("rime_ai_simp");setRuntimeOption("ascii_mode",false)}
            for(paged in listOf(false,true)) {
                for(ch in "xianzaishurufahouxuanyouenti")session.runOnReady {processKey(ch.code)}
                val candidates=session.runOnReady {getCandidates(0,10)}
                val index=candidates.indexOfFirst {it.text=="现在"}
                assertTrue("Prefix candidate is available",index>=0)
                val selected=session.runOnReady {if(paged)selectPagedCandidate(index) else selectCandidate(index)}
                assertTrue(selected)
                assertTrue(session.run {rawInputCached}.contains("shurufa"))
                assertTrue(session.run {compositionCached.preedit}.orEmpty().startsWith("现在"))
                assertTrue(session.runOnReady {getCandidates(0,5)}.isNotEmpty())
                session.runOnReady {clearComposition()}
            }
        } finally {
            session.runOnReady {clearComposition()};RimeDaemon.destroySession("segmented-candidate-test");store.update {old}
        }
    }
}
