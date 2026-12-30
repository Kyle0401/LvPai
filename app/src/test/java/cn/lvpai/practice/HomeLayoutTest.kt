package cn.lvpai.practice

import org.junit.Assert.*
import org.junit.Test

class HomeLayoutTest {
    @Test fun phoneAndSplitScreenKeepNaturalSize(){
        for((w,h) in listOf(320f to 550f, 390f to 820f, 540f to 900f)){
            val layout=HomeLayout(w,h)
            assertFalse(layout.wide)
            assertEquals(1f,layout.scale,0f)
        }
        val landscape=HomeLayout(780f,350f)
        assertTrue(landscape.wide)
        assertEquals(1f,landscape.scale,0f)
    }

    @Test fun tabletUsesBothDimensionsForScaling(){
        val portrait=HomeLayout(800f,1280f)
        val landscape=HomeLayout(1280f,800f)
        assertFalse(portrait.wide)
        assertTrue(landscape.wide)
        assertTrue(portrait.scale>1f)
        assertEquals(1.25f,landscape.scale,0.001f)
        assertEquals(1f,HomeLayout(1920f,420f).scale,0f)
        assertEquals(1.6f,HomeLayout(2560f,1440f).scale,0f)
    }
}
