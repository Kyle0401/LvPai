package cn.lvpai.practice

import org.junit.Test
import org.junit.Assert.*
import kotlin.math.*

class TunerTest {
    @Test fun allKeysAndIntervals(){
        var checks=0
        for(t in Temper.entries) for(k in Tuning.keys)for(minor in listOf(false,true)){
            val a=Tuning(t,k,minor)
            assertEquals(442.0,a.hz(69),1e-9)
            for(i in 24..108){
                assertTrue(a.hz(i)<a.hz(i+1))
                assertEquals(i,a.pitch(a.hz(i)).midi)
                assertEquals(2.0,a.hz(i+12)/a.hz(i),1e-10)
                checks++
            }
        }
        assertEquals(556.885104,Tuning().hz(73),1e-5)
        assertEquals(559.40625,Tuning(Temper.FIFTH).hz(73),1e-7)
        assertEquals(552.5,Tuning(Temper.JUST).hz(73),1e-8)
        assertEquals(298.35,Tuning(Temper.JUST,"C").hz(62),1e-6)
        assertEquals(442*2/3.0,Tuning(Temper.JUST,"D").hz(62),1e-6)
        assertEquals("F♯4",Tuning(Temper.JUST,"G").noteName(66))
        assertEquals("B♭3",Tuning(Temper.JUST,"F").noteName(58))
        assertEquals(13.686286,Tuning.spans(442.0,Tuning().hz(73)).first().cents,0.00001)
        assertEquals(8.0,Tuning.spans(442.0*2.0.pow(-3/1200.0),552.5*2.0.pow(5/1200.0)).first().cents,1e-8)
        assertEquals(2,Tuning.spans(442.0,442*sqrt(2.0)).size)
        assertEquals("5∶2",Tuning.spans(200.0,500.0)[0].ratio)
        println("TUNING mapped checks=$checks")
    }

    private val plain=doubleArrayOf(1.0)
    private val bow=doubleArrayOf(1.0,0.71,0.41,0.28,0.21,0.26,0.15,0.09,0.04)
    private fun partials(rate:Int,f:Double,gain:Double,shape:DoubleArray,begin:Int=0,end:Int=rate*2):DoubleArray{
        val pcm=DoubleArray(rate*2)
        for(k in shape.indices) {
            if(f*(k+1)>rate*0.48)break
            val phase=(k+1)*2*PI*f/rate
            for(j in begin until end)pcm[j]+=gain*shape[k]*sin(j*phase+k*0.47+f*0.011)
        }
        return pcm
    }
    private data class Result(val ok:Int,val firstMs:Int,val worst:Double,val falseDuo:Int)
    private fun runCase(rate:Int, a:Double,b:Double, x:DoubleArray,y:DoubleArray?):Result{
        val engine=if(b>0)PitchEngine(rate,PitchMode.DOUBLE_STOP) else PitchEngine(rate)
        val chunk=ShortArray(engine.hop)
        var ok=0
        var streak=0
        var first=0
        var worst=0.0
        var falseDuo=0
        var firstFailure=true
        fun err(f:Double,ref:Double)=if(f<=0) 999.0 else abs(Tuning.cents(f/ref))
        repeat(100){i->
            for(j in chunk.indices){
                val pos=i*chunk.size+j
                chunk[j]=((x[pos]+(y?.get(pos)?:0.0))*3300).roundToInt().toShort()
            }
            val s=engine.accept(chunk)
            val e=if(b==0.0) (if(s.hi>0)999.0 else err(s.lo,a))
                else if(s.hi>0) maxOf(err(s.lo,a),err(s.hi,b),err(s.hi/s.lo,b/a)) else 999.0
            val good=e<=if(b==0.0)2.0 else 5.0
            if(i in 12..86){
                if(!good && firstFailure){
                    firstFailure=false
                    println("Unexpected frame $i, wanted $a / $b, saw ${s.lo} / ${s.hi}")
                }
                if(good)ok++
                if(s.hi>0 && b==0.0)falseDuo++
                worst=max(worst,e)
            }
            streak=if(good) streak+1 else 0
            if(streak==3 && first==0)first=(i+1)*20
        }
        return Result(ok,first,worst,falseDuo)
    }
    private fun report(tag:String,r:List<Result>){
        val sorted=r.map{it.firstMs}.filter{it>0}.sorted()
        fun at(p:Double)=sorted.getOrNull(ceil(p*sorted.size).toInt()-1)
        println("$tag cases=${r.size} frames=${r.sumOf{it.ok}}/${75*r.size} min=${r.minOf{it.ok}}/75 worstCt=${fmt(r.maxOf{it.worst},3)} falseSecond=${r.sumOf{it.falseDuo}} firstP50=${at(0.5)} firstP95=${at(.95)} misses=${r.size-sorted.size}")
    }

    @Test fun singleAndOvertones(){
        val baselines=mutableListOf<Result>()
        val extra=mutableListOf<Result>()
        for(m in 24..108){
            val f=Tuning().hz(m)
            val rate=if(m%2==0)48000 else 44100
            val r=runCase(rate,f,0.0,partials(rate,f,1.0,if(m%3==0)plain else bow),null)
            if(r.ok<72)println("single outlier MIDI=$m $r")
            if(m in 36..96)baselines.add(r) else extra.add(r)
        }
        report("SINGLE C2-C7",baselines);report("EXTENDED",extra)
        val tricky=doubleArrayOf(.25,1.0,.35,.22,.12,.04)
        val single=runCase(48000,442.0,0.0,partials(48000,442.0,1.0,tricky),null)
        report("STRONG2",listOf(single))
        assertEquals(0,single.falseDuo)
        assertTrue(baselines.sumOf{it.ok}>=.95*75*baselines.size)
    }
    @Test fun singleModeTracksTheDominantVoiceOnly(){
        for(rate in listOf(44100,48000)){
            val low=partials(rate,442.0,0.38,bow)
            val high=partials(rate,552.5,1.0,bow)
            val single=runCase(rate,552.5,0.0,low,high)
            assertEquals(0,single.falseDuo)
            assertTrue(single.ok>=70)
            assertTrue(runCase(rate,442.0,552.5,low,high).ok>=70)
        }
    }
    @Test fun concurrentTones(){
        val all=mutableListOf<Result>()
        val oct=mutableListOf<Result>()
        val rate=48000
        for(base in listOf(196.444444,442.0)){
            val low=partials(rate,base,1.0,bow)
            for(span in listOf(1.2,1.25,1.5,1.6,5/3.0,2.0))for(db in listOf(-6,0,6))for(ct in listOf(-20,-10,0,10,20)){
                val f=base*span*2.0.pow(ct/1200.0)
                val r=runCase(rate,base,f,low,partials(rate,f,10.0.pow(db/20.0),bow))
                if(span==2.0) {
                    oct.add(r)
                    if(r.ok<68)println("octave outlier $base $db $ct $r")
                } else {
                    all.add(r)
                    if(r.ok<68)println("duo outlier $base $span $db $ct $r")
                }
            }
        }
        report("DUO",all);report("OCTAVE simultaneous",oct)
        assertTrue(all.all{it.ok>=68})
    }
    @Test fun delayedOctaveAndRelease(){
        val rate=48000
        val x=partials(rate,442.0,1.0,bow)
        val y=partials(rate,884.0,1.0,bow,rate/2,rate*3/2)
        val engine=PitchEngine(rate,PitchMode.DOUBLE_STOP)
        val signals=List(100){i->engine.accept(ShortArray(engine.hop){j->
            val pos=i*engine.hop+j
            ((x[pos]+y[pos])*3000).toInt().toShort()
        })}
        println("OCTAVE staggered detected=${signals.slice(38..68).count{it.hi>0}}/31 residual=${signals.takeLast(10).count{it.hi>0}}/10")
        assertTrue(signals.take(22).none{it.hi>0})
        assertTrue(signals.slice(38..68).count{it.hi>0}>=28)
        assertTrue(signals.takeLast(10).none{it.hi>0})
    }
    @Test fun uncorrelatedInputs(){
        val noise=kotlin.random.Random(442)
        val p=PitchEngine(48000)
        var falsePitches=0
        val signal=ShortArray(p.hop)
        repeat(100){
            for(j in signal.indices)signal[j]=noise.nextInt(-850,851).toShort()
            if(p.accept(signal).lo>0)falsePitches++
        }
        println("NOISE false=$falsePitches/100")
        assertTrue(falsePitches<=3)
        repeat(10){assertEquals(0.0,p.accept(ShortArray(p.hop)).lo,0.0)}
    }
    @Test fun mixedTimbre(){
        val cases=mutableListOf<Result>()
        val flute=doubleArrayOf(1.0,.1,.043)
        val strings=doubleArrayOf(.63,1.0,.51,.36,.46,.11,.09,.18,.03)
        for(key in listOf(48,55,60,62,69,76)){
            val f=Tuning().hz(key)
            for(interval in listOf(3,4,7,8,9)){
                val g=Tuning().hz(key+interval)
                val x=partials(44100,f,.9,strings)
                val y=partials(44100,g,.7,flute)
                val r=runCase(44100,f,g,x,y)
                cases.add(r)
                if(r.ok<68)println("mixed outlier $key $interval $r")
            }
        }
        report("MIXED 44.1k",cases)
        assertTrue(cases.sumOf{it.ok}>=.90*75*cases.size)
    }
}
