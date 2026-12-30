package cn.lvpai.practice

import org.junit.Test
import org.junit.Assert.*
import kotlin.math.*

class BeatTest{
    @Test fun tenMinuteDrift(){
        for(rate in listOf(44100,48000))for(speed in listOf(20,137,400)){
            val r=Rhythm(bpm=speed,split=Split.THREE)
            val time=Timeline(rate)
            val count=speed*10*3
            var maximum=0.0
            repeat(count+1){j->
                val actual=time.next(r).sample
                val theory=j*(rate*60.0)/(speed*3.0)
                maximum=max(maximum,abs(actual-theory))
            }
            println("CLOCK fs=$rate bpm=$speed events=${count+1} maxFrames=${fmt(maximum,6)}")
            assertTrue(maximum<=1)
        }
    }
    @Test fun groupsAndUnits(){
        val rate=48000
        fun beats(r:Rhythm):List<Int>{
            val t=Timeline(rate)
            return List(r.count+1){t.next(r)}.filter{it.level>=2}.map{(it.sample/48).toInt()}
        }
        val six=Rhythm(bpm=60).meter(6,8)
        assertEquals(listOf(0,1000,2000),beats(six))
        assertEquals(beats(six),beats(six.copy(split=Split.GROUP)))
        val five=Rhythm(bpm=120).meter(5,8)
        assertEquals(listOf(0,1000,2500),beats(five))
        assertEquals(listOf(0,1500,2500),beats(five.regroup(listOf(3,2))))
        assertNull(Rhythm.parseGrouping("2+2+2",7))
        assertEquals(listOf(2,3,2),Rhythm.parseGrouping("2+3+2",7))
        for(n in 1..32)for(d in listOf(1,2,4,8,16,32)) for(s in Split.entries){
            val r=Rhythm(bpm=137).meter(n,d).copy(split=s)
            val clock=Timeline(rate)
            repeat(r.count*s.offsets.size){clock.next(r)}
            assertEquals(1L,clock.cursor.bar)
            assertEquals(n*rate*60.0/137/r.unit,clock.nextSample.toDouble(),0.51)
        }
    }
    @Test fun training(){
        val r=Rhythm(ramp=true,gaps=true,target=96)
        val time=Timeline(48000)
        val events=List(40*4){time.next(r)}
        for(x in events){
            assertEquals(80+4*min(4,(x.pos.bar/8).toInt()),x.tempo)
            assertEquals(x.pos.bar%8>=4,x.silent)
            assertEquals(x.silent,x.level==0)
        }
        assertEquals(84,events[32].tempo)
        assertEquals(96,events[128].tempo)
        assertEquals(24L*48000,events[32].sample)
        println("TRAIN bars 1/5/9/33: ${listOf(0,16,32,128).map{events[it].let{x->x.tempo to x.silent}}}")
    }
    @Test fun tap(){
        val tap=Tapper()
        assertNull(tap.tap(5000))
        assertEquals(120,tap.tap(5500))
        assertEquals(120,tap.tap(6000))
        assertNull(tap.tap(9900))
        assertEquals(20,tap.tap(12900))
        assertEquals(400,tap.tap(13050))
    }
    @Test fun clickRejectionAndDuo(){
        val rate=48000
        for(v in Timbre.entries){
            val r=Rhythm(bpm=137,voice=v,split=Split.TWO)
            val render=Renderer(rate)
            val p=PitchEngine(rate)
            val dual=PitchEngine(rate,PitchMode.DOUBLE_STOP)
            val data=ShortArray(p.hop)
            var last=-100
            var rejected=0
            var ok=0
            var clicks=0
            for(j in 0..249){
                render.fill(data,r){last=j;clicks++}
                if(p.accept(data,nearClick=j-last<=8).lo>0)rejected++
                for(i in data.indices){
                    val t=2*PI*(i+j*data.size)/rate
                    // Explicit time-domain mix of the app's clicks and simultaneous tones.
                    val v0=data[i]*0.52+3000*(sin(442*t)+sin(663*t))
                    data[i]=v0.toInt().toShort()
                }
                val frame=dual.accept(data,nearClick=j-last<=8)
                if(j>=12 && abs(Tuning.cents(frame.lo/442))<5 && abs(Tuning.cents(frame.hi/663))<5)ok++
            }
            println("CLICK $v count=$clicks false=$rejected/250 duoGood=$ok/238")
            assertEquals(0,rejected)
            assertTrue(ok>=215)
        }
    }
}
