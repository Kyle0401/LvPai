package cn.lvpai.practice

import kotlin.math.*

enum class PitchMode { SINGLE, DOUBLE_STOP }

/** Four-to-one anti-aliasing followed by a 20 ms hop. Kept free of Android dependencies
 * so offline tests go through the same input path as the microphone. */
class PitchEngine(val sampleRate: Int, val mode: PitchMode = PitchMode.SINGLE) {
    val hop = sampleRate / 50
    private val rate = sampleRate / 4.0
    private val fir = DoubleArray(41) { j ->
        val x = j - 20
        (if(x == 0) 0.204 else sin(0.204 * PI * x)/(PI*x)) * (0.54-0.46*cos(2*PI*j/40))
    }
    private val fifo = DoubleArray(64)
    private var at=0
    private val recent = DoubleArray(2048)
    private var stored=0
    private val fft = Spectrum()
    private var previous=Sound()
    private var older=Sound()
    private var lastLow=0.0
    private val octave = OctaveEvidence()
    private val yinD=DoubleArray(410)

    fun accept(pcm: ShortArray, count: Int=pcm.size, nearClick: Boolean=false): Sound {
        val total=(count+(at and 3))/4
        require(total in 1..1024)
        recent.copyInto(recent,0,total)
        var off=2048-total
        for(i in 0 until count){
            fifo[at and 63]=pcm[i]/32768.0
            at++
            if(at and 3 == 0){
                var s=0.0
                for(k in fir.indices) s+=fir[k]*fifo[(at-1-k) and 63]
                recent[off++]=s
            }
        }
        stored=min(2048,stored+total)
        if(stored < rate*0.076) return Sound()
        val n=min(stored, (rate*0.12).roundToInt())
        val from = recent.size-n
        var mean=0.0
        for(j in from..2047) mean+=recent[j]
        mean/=n
        var power=0.0
        var loudest=0.0
        var quietest=Double.MAX_VALUE
        var endEnergy=0.0
        for(j in 0..7){
            var e=0.0
            for(i in from+j*n/8 until from+(j+1)*n/8){ val v=recent[i]-mean; e+=v*v }
            quietest=min(quietest,e); loudest=max(loudest,e); power+=e
            if(j>=6)endEnergy+=e
        }
        val rms=sqrt(power/n)
        // Reject isolated short impulses (including our own clicks) rather than blanking
        // a fixed time slice at every beat, which would erase simultaneous attacks.
        if(rms<0.00031 || power < loudest*(if(nearClick) 1.85 else 1.35) ||
            (nearClick && quietest < loudest*0.0005 && power < loudest*3.0) ||
            endEnergy < power * 0.0004){
            return filter(Sound(level=rms))
        }
        val peaks=fft.peaks(recent,from,mean,rate)
        if(peaks.isEmpty())return filter(Sound(level=rms))
        val strongest=peaks.first().mag
        // A flat spectrum still has local peaks. Require tonal energy relative to the
        // entire window plus a stable candidate across hops to reject broadband noise.
        if(strongest < rms*n*(if(nearClick) 0.086 else 0.081))return filter(Sound(level=rms))
        val yin=yinPitch(from,n)
        val result=pick(peaks,yin,rms,nearClick)
        return filter(result)
    }

    /** YIN cumulative mean normalized difference. Used as independent evidence of a
     * fundamental, never as a second frequency in the absence of a spectral peak. */
    private fun yinPitch(from:Int,n:Int):Double{
        val limit=min((rate/30).toInt(), n/2-1)
        var sum=0.0
        for(t in 1..limit){
            var d=0.0
            var i=from
            val end=from+n-limit
            while(i<end) {
                val a=recent[i]-recent[i+t]
                d+=a*a
                i+=2
            }
            sum+=d
            yinD[t]=d*t/(sum+1e-20)
            if(t>=4 && yinD[t-1]<0.145 && yinD[t-1]<=yinD[t] && yinD[t-1]<yinD[t-2]){
                val curvature=yinD[t]+yinD[t-2]-2*yinD[t-1]
                val correction=0.5*(yinD[t-2]-yinD[t])/(curvature+1e-15)
                return rate/(t-1+correction)
            }
        }
        return 0.0
    }

    private fun matches(hz: Double, base: Double): Int {
        if(base<=0) return 0
        val h=(hz/base).roundToInt()
        if(h !in 1..48)return 0
        return if(abs(hz-base*h)<max(3.6, hz*0.0076)) h else 0
    }

    private fun pick(peaks: List<Partial>, yin:Double, rms:Double, click:Boolean):Sound{
        val ref=peaks.first().mag
        val candidates=ArrayList<Partial>()
        for(p in peaks){
            if(p.f !in 30.0..4350.0 || p.mag<ref*0.065)continue
            var score=p.mag
            for(q in peaks){
                val h=matches(q.f,p.f)
                if(h>=2)score+=q.mag*0.93/sqrt(h*0.5)
            }
            if(yin>0 && abs(yin/p.f-1)<0.025)score+=ref*0.50
            candidates.add(Partial(p.f,score))
        }
        if(candidates.isEmpty()) return Sound(level=rms)
        var first=candidates.maxBy{it.mag}.f
        // A much louder second harmonic must not displace a visible lower fundamental.
        for(p in peaks){
            if(p.mag<ref*0.13 || p.f<30 || matches(first,p.f)<2)continue
            if(matches(first,p.f) in 2..4 && (peaks.count { matches(it.f,p.f)>0 }>=2)) first=p.f
        }
        // The strongest supported fundamental can be the upper note. In single
        // mode skip the second voice search and octave evidence altogether.
        if(mode==PitchMode.SINGLE) return Sound(lo=refined(peaks,first),level=rms)
        val a=peaks.minBy { abs(it.f-first) }
        var other=0.0
        var strength=0.0
        for(p in peaks){
            if (p.f !in 30.0..4350.0 || matches(p.f,first)>0 || matches(first,p.f)>0 ||
                abs(p.f-first)<max(19.0,first*0.022)) continue
            var support=0.0
            var harmonics=0
            for(q in peaks){
                val h=matches(q.f,p.f)
                if(h>=2 && matches(q.f,first)==0){
                    support += q.mag/sqrt(h.toDouble())
                    if (q.mag>ref*0.052) harmonics++
                }
            }
            val minimum = when {
                harmonics>=2 -> 0.095
                harmonics==1 -> 0.14
                click -> 0.34
                else -> 0.24
            }
            if(p.mag < ref*minimum)continue
            val score=p.mag+support
            if(score>strength){strength=score;other=p.f}
        }
        // If one of the two strongest candidates is itself a partial of a weaker
        // source, use the lower peak only if it explains that candidate.
        if(other>0.0) for(p in peaks) {
            if(p.mag>ref*0.16 && p.f>=30 && matches(p.f,first)==0 && matches(other,p.f) in 2..4) other=p.f
        }
        val upper=octave.detect(peaks,a,abs(lastLow/first-1)<0.022,
            previous.hi==0.0 && abs(previous.lo/first-2)<0.025 && abs(older.lo/first-2)<0.025,click)
        lastLow=first
        if(upper>0 && (other==0.0 || abs(other/first-2)<0.045 ||
                    (other/first>3.8 && abs(other/upper-(other/upper).roundToInt())<0.11))){
            return Sound(first,upper,rms)
        }
        // Do not mistake a displaced upper partial for a new voice two octaves up.
        // It may be the second harmonic of a slightly mistuned octave whose two
        // fundamentals share one analysis lobe.
        if(other>3.9*first && abs(other/(4*first)-1)<.016 && abs(other/(4*first)-1)>.006 &&
            peaks.any{abs(it.f/(2*first)-1)<.017 && it.mag>ref*.18}){
            val related=peaks.filter{val h=(it.f/other*2).roundToInt()
                h in 3..8 && abs(Tuning.cents(it.f/(other*h*.5)))<5}
            other=if(related.isNotEmpty()) related.map{p->p.f/(p.f/other*2).roundToInt()}.average() else 0.0
        }
        val x=refined(peaks,first,other)
        if(other==0.0)return Sound(x,0.0,rms)
        val y=refined(peaks,other,first)
        return Sound(min(x,y),max(x,y),rms)
    }

    private fun refined(peaks:List<Partial>, base:Double, second:Double=0.0):Double {
        var weight=0.0
        var total=0.0
        for(q in peaks){
            val h=matches(q.f,base)
            if(h !in 1..7 || (h>1 && matches(q.f,second)>0))continue
            if(h>1 && abs(q.f/h-base)>max(1.1,base*0.003))continue
            val w=q.mag * (if(h==1) 2.2 else 1.0)
            total+=w*(q.f/h)
            weight+=w
        }
        return if(weight>0.0)total/weight else base
    }

    private fun filter(raw:Sound):Sound{
        fun stable(f:Double):Double{
            if(f==0.0)return 0.0
            fun nearest(s:Sound)=if(abs(s.lo-f)<abs(s.hi-f)) s.lo else s.hi
            val p=nearest(previous)
            val o=nearest(older)
            if(abs(p-f)>f*0.035 && abs(o-f)>f*0.035)return 0.0
            return if(abs(o-f)<f*0.01 && abs(p-f)<f*0.01) (o+p*2+f*3)/6 else f
        }
        val lo=stable(raw.lo)
        val hi=stable(raw.hi)
        older=previous
        previous=raw
        if(raw.lo==0.0){lastLow=0.0}
        return if(lo==0.0) Sound(hi,0.0,raw.level) else Sound(lo,hi,raw.level)
    }
}

private data class Partial(val f:Double, val mag:Double)

/** Test a second harmonic series against the null hypothesis of one rich sound.
 * A change in the even spectrum can expose an independently arriving upper note.
 * A strong second harmonic alone is deliberately insufficient. */
private class OctaveEvidence {
    private val base=DoubleArray(4)
    private val profile=DoubleArray(4)
    private var held=0
    private var changed=0
    private var fromAbove=false

    fun detect(p:List<Partial>,low:Partial,same:Boolean,arriving:Boolean,click:Boolean):Double{
        val f=low.f
        if(!same){ held=0;changed=0;fromAbove=arriving }
        if(f>2150)return 0.0
        // Near-unison beating between the lower note's second harmonic and the
        // upper fundamental can push the merged peak well outside the true pair.
        val fundamental=p.filter{abs(it.f/(2*f)-1)<0.034}.maxByOrNull{it.mag}
        val estimates=ArrayList<Pair<Double,Int>>()
        var odd=0.0
        var highEven=0.0
        var upperCount=0
        profile.fill(0.0)
        for(q in p){
            val h=(q.f/f).roundToInt()
            if(h !in 2..20 || abs(q.f/(h*f)-1)>0.016)continue
            if(h%2!=0){
                if(h>=5)odd+=q.mag
                continue
            }
            if(h<=8)profile[h/2-1]=max(profile[h/2-1],q.mag/low.mag)
            if(h>=4) estimates.add(Pair(q.f/(h/2),h))
            if(h>=6){highEven+=q.mag;upperCount++}
        }
        // Several independently resolved partials at a common detuning are
        // stronger evidence than the ambiguous, possibly merged, lowest peak.
        val shifted=estimates.filter{abs(Tuning.cents(it.first/(2*f)))>3.5}
        val group=shifted.map{a-> shifted.filter{abs(Tuning.cents(it.first/a.first))<3.5}}
            .maxByOrNull{it.size}
        if(group!=null && group.size>=2 && group.any{it.second>=6} &&
            (group.size>=3 || (fundamental!=null && abs(Tuning.cents(fundamental.f/group.first().first))<15.0))){
            return group.map{it.first}.sorted()[group.size/2]
        }
        if(fundamental==null || abs(fundamental.f/(2*f)-1)>.016){
            held=0;changed=0;fromAbove=false;return 0.0
        }
        if(held==0)profile.copyInto(base)
        val upperGain=profile[0]
        val movement=profile.indices.sumOf{abs(profile[it]-base[it])}
        val separate=held>=4 && movement>0.64 && (1..3).sumOf{abs(profile[it]-base[it])}>0.25
        if(separate && !click)changed++ else if(!separate)changed=0
        if(changed==0 && !click && held<5){
            for(i in base.indices)base[i]=base[i]*.66+profile[i]*.34
        }
        held++
        // Require a sustained alternating comb, not just one loud partial.
        val comb=upperCount>=3 && highEven>max(odd*2.65,low.mag*.69) &&
            profile[1]>.31 && upperGain>.26 && held>=3
        if(fromAbove && upperGain<.30)fromAbove=false
        if(!comb && changed<2 && !fromAbove)return 0.0
        val aligned=estimates.filter{abs(Tuning.cents(it.first/fundamental.f))<6.0}
        return if(aligned.size>=2)aligned.map{it.first}.sorted()[aligned.size/2] else fundamental.f
    }
}

/** Radix-2 FFT and three-bin log-magnitude interpolation on a zero-padded Hann window. */
private class Spectrum {
    private val size=4096
    private val re=DoubleArray(size)
    private val im=DoubleArray(size)
    private val back=IntArray(size) { Integer.reverse(it) ushr 20 }
    private val cosines=DoubleArray(size/2) { cos(2*PI*it/size) }
    private val sines=DoubleArray(size/2) { -sin(2*PI*it/size) }
    private var window=DoubleArray(0)
    fun peaks(samples:DoubleArray,from:Int,mean:Double,rate:Double): List<Partial>{
        val n=samples.size-from
        if(window.size!=n)window=DoubleArray(n){0.5-0.5*cos(2*PI*it/(n-1))}
        re.fill(0.0); im.fill(0.0)
        for(i in 0 until n)re[back[i]]=(samples[from+i]-mean)*window[i]
        var block=2
        while(block<=size){
            val half=block/2
            val step=size/block
            var start=0
            while(start<size){
                var tw=0
                for(i in start until start+half){
                    val j=i+half
                    val a=re[j]*cosines[tw]-im[j]*sines[tw]
                    val b=im[j]*cosines[tw]+re[j]*sines[tw]
                    re[j]=re[i]-a; im[j]=im[i]-b; re[i]+=a; im[i]+=b
                    tw+=step
                }
                start+=block
            }
            block*=2
        }
        var high=0.0
        for(i in 1 until size/2){
            re[i]=re[i]*re[i]+im[i]*im[i]
            if(i>=10)high=max(high,re[i])
        }
        val peaks=ArrayList<Partial>()
        for(i in 9 until size/2-1){
            if(re[i]<high*0.0016 || re[i]<=re[i-1] || re[i]<re[i+1])continue
            val a=ln(re[i-1]+1e-24)
            val b=ln(re[i]+1e-24)
            val c=ln(re[i+1]+1e-24)
            val d=0.5*(a-c)/(a-2*b+c)
            peaks.add(Partial((i+d)*rate/size,sqrt(re[i])))
        }
        peaks.sortByDescending{it.mag}
        return if(peaks.size>26)peaks.subList(0,26) else peaks
    }
}
