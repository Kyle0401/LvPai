package cn.lvpai.practice

import kotlin.math.*
import kotlin.random.Random

enum class Split(val label: String, val offsets:DoubleArray) {
    GROUP("只打组首", doubleArrayOf(0.0)),
    BASIC("原拍",doubleArrayOf(0.0)),
    TWO("二等分",doubleArrayOf(0.0,0.5)),
    THREE("三连音",doubleArrayOf(0.0,1.0/3,2.0/3)),
    FOUR("四等分",doubleArrayOf(0.0,0.25,0.5,0.75)),
    DOT("附点",doubleArrayOf(0.0,0.75)),
    REVERSE("反附点",doubleArrayOf(0.0,0.25))
}
enum class Timbre(val title:String) { WOOD("木鱼"), DIGITAL("电子音"), CLASSIC("机械") }

data class Rhythm(
    val bpm:Int=80, val count:Int=4, val den:Int=4, val unit:Int=1,
    val groups:List<Int> = listOf(2,2), val accents:List<Int> = listOf(3,1,2,1),
    val split:Split=Split.BASIC,val voice:Timbre=Timbre.WOOD,val volume:Int=70,
    val ramp:Boolean=false,val every:Int=8,val inc:Int=4,val target:Int=120,
    val gaps:Boolean=false,val onBars:Int=4,val offBars:Int=4,val hide:Boolean=false
){
    init{
        require(bpm in 20..400 && count in 1..32 && den in listOf(1,2,4,8,16,32))
        require(unit in 1..3 && groups.sum()==count && groups.all{it>0})
        require(accents.size==count && accents.all{it in 0..3} && volume in 0..100)
        require(every in 1..99 && inc in 1..40 && target in 20..400 && onBars in 1..99 && offBars in 1..99)
    }
    val meter get()="$count/$den"
    val label get()=unitLabel(den,unit)
    fun bpmAt(bar:Long)=if(!ramp) bpm else min(max(bpm,target).toLong(),bpm + (bar/every)*inc).toInt()
    fun silent(bar:Long) = gaps && bar%(onBars+offBars)>=onBars
    fun groupStart(beat: Int):Boolean{
        var n=0
        for(g in groups){if(n==beat)return true;n+=g}
        return false
    }
    fun regroup(parts:List<Int>):Rhythm {
        val n=parts.sum()
        val levels=MutableList(n){1}
        var pos=0
        for(g in parts){levels[pos]=if(pos==0)3 else 2;pos+=g}
        return copy(count=n,groups=parts.toList(),accents=levels.toList())
    }
    fun meter(n:Int,d:Int):Rhythm{
        val compound=d==8 && n%3==0 && n>=6
        val parts=when {
            compound -> List(n/3){3}
            n==4 -> listOf(2,2)
            n==5 -> listOf(2,3)
            n==7 -> listOf(2,2,3)
            else -> listOf(n)
        }
        return regroup(parts).copy(den=d,unit=if(compound)3 else 1,split=Split.BASIC)
    }
    companion object {
        fun unitLabel(d:Int,k:Int):String{
            val prefix=if(k==3)"附点" else ""
            val v=when(if(k==1)d else d/2){
                0 -> "二全音符"
                1 -> "全音符"
                2 -> "二分音符"
                4 -> "四分音符"
                8 -> "八分音符"
                16 -> "十六分音符"
                else -> "三十二分音符"
            }
            return prefix+v
        }
        fun parseGrouping(raw:String,count:Int):List<Int>?{
            val parts=raw.replace('＋','+').split('+').map{it.trim().toIntOrNull()?:return null}
            return parts.takeIf{it.all{v->v in 1..32} && it.sum()==count}
        }
    }
}

data class Cursor(val bar:Long=0,val beat:Int=0,val sub:Int=0)
data class Tick(val sample:Long, val pos:Cursor, val tempo:Int, val level:Int, val silent:Boolean)
class Timeline(private val rate:Int, start: Cursor=Cursor()){
    private var bar=start.bar
    private var beat=start.beat
    private var sub=start.sub
    private var clock=0.0
    val nextSample get()=clock.roundToLong()
    val cursor get()=Cursor(bar,beat,sub)
    fun next(r:Rhythm):Tick{
        if(beat>=r.count){beat=0;sub=0}
        val parts=r.split.offsets
        if(sub>=parts.size)sub=0
        val bpm=r.bpmAt(bar)
        val silent=r.silent(bar)
        val level=when{
            silent || r.accents[beat]==0 -> 0
            r.split==Split.GROUP && !r.groupStart(beat) -> 0
            sub==0 -> r.accents[beat]
            else -> 4 // subdivision
        }
        val event=Tick(nextSample,cursor,bpm,level,silent)
        val slice=(if(sub==parts.lastIndex) 1.0 else parts[sub+1])-parts[sub]
        // Keep fractions of a sample. Rounding each duration accumulates drift.
        clock += rate*60.0/bpm/r.unit*slice
        sub++
        if(sub==parts.size){
            sub=0;beat++
            if(beat==r.count){beat=0;bar++}
        }
        return event
    }
}

/** Synthesize short, non-melodic click sounds once, away from the playback loop. */
class ClickBank(rate:Int){
    private val sounds=Array(Timbre.entries.size){v->Array(5){accent->
        val random=Random(157+v*13+accent)
        val hz=when(accent){3->1560.0;2->1200.0;1->900.0;else->2200.0}
        val gain=when(accent){3->0.87;2->0.63;1->0.46;4->0.27;else->0.0}
        DoubleArray((rate*0.027).toInt()){ i->
            val t=i.toDouble()/rate
            val phase=2*PI*hz*t
            val noise=random.nextDouble(-1.0,1.0)
            val timbre=when(Timbre.entries[v]){
                Timbre.WOOD -> (0.73*sin(phase*(1.0+0.085*exp(-t*420)))+0.27*sin(phase*1.73))*exp(-t*212)
                Timbre.DIGITAL -> (0.8*sin(phase)+0.2*sin(phase*2.0))*exp(-t*180)
                Timbre.CLASSIC -> (0.52*noise+0.38*sin(phase*1.58)+0.1*sin(phase*3.1))*exp(-t*335)
            }
            gain*min(1.0,t*3800)*min(1.0,(0.027-t)*1600)*timbre
        }
    }}
    fun get(voice:Timbre,accent:Int)=sounds[voice.ordinal][accent]
}

class Renderer(rate:Int,start:Cursor=Cursor()){
    val timeline=Timeline(rate,start)
    private val bank=ClickBank(rate)
    private var frame=0L
    private val mix=DoubleArray(4096)
    fun fill(buffer:ShortArray,r:Rhythm,onEvent:(Tick)->Unit){
        val end=frame+buffer.size
        while(timeline.nextSample<end){
            val t=timeline.next(r)
            onEvent(t)
            if(t.level==0 || r.volume==0)continue
            val click=bank.get(r.voice,t.level)
            for(i in click.indices)mix[((t.sample+i).toInt() and 4095)]+=click[i]*r.volume*0.01
        }
        for(i in buffer.indices){
            val pos=frame.toInt() and 4095
            buffer[i]=(32765.0*mix[pos].coerceIn(-1.0,1.0)).toInt().toShort()
            mix[pos]=0.0;frame++
        }
    }
}

class Tapper {
    private val gaps=ArrayDeque<Long>()
    private var last:Long=0
    fun tap(time:Long):Int?{
        val delta=time-last
        if(last==0L || delta>3100 || delta<=0){gaps.clear(); last=time;return null}
        if(delta<115)return null
        if(gaps.isNotEmpty() && abs(gaps.average()-delta)>0.4*gaps.average())gaps.clear()
        if(gaps.size>=7)gaps.removeFirst()
        gaps.addLast(delta);last=time
        return (60000.0/gaps.average()).roundToInt().coerceIn(20,400)
    }
}
