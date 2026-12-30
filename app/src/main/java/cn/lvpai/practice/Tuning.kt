package cn.lvpai.practice

import kotlin.math.*
import java.util.Locale

enum class Temper(val label: String) { EQUAL("十二平均律"), FIFTH("五度相生律"), JUST("纯律") }

data class Pitch(val note: String, val midi: Int, val hz: Double, val target: Double, val cents: Double)
data class Span(val name: String, val ratio: String, val cents: Double)
data class Sound(val lo: Double = 0.0, val hi: Double = 0.0, val level: Double = 0.0)
fun fmt(x: Double, places: Int = 1) = String.format(Locale.ROOT, "%." + places + "f", x)
fun delta(cents: Double, interval: Boolean = false): String {
    val sign = when {
        abs(cents) < 0.05 -> "准确"
        interval -> if (cents < 0) "偏窄" else "偏宽"
        else -> if (cents < 0) "偏低" else "偏高"
    }
    return "$sign " + fmt(abs(cents)) + " 音分"
}

data class Tuning(val temper: Temper = Temper.EQUAL, val key: String = "A", val minor: Boolean = false) {
    val root = pc(key)
    val isMinor get() = minor && temper == Temper.JUST
    val title get() = if (temper == Temper.EQUAL) temper.label else temper.label + " · " + key +
        if (temper == Temper.JUST) (if (minor) " 小调" else " 大调") else ""
    private val offset = DoubleArray(12) { i ->
        val n = mod12(i - root)
        when (temper) {
            Temper.EQUAL -> 0.0
            Temper.FIFTH -> {
                val step = (-5..6).first { mod12(it * 7) == n }
                step * (cents(1.5) - 700)
            }
            Temper.JUST -> cents((if (minor) naturalMinor else major)[n]) - n * 100
        }
    }
    // Anchor the whole transposed table at A, rather than anchoring the tonic to equal temperament.
    fun hz(midi: Int) = 442.0 * 2.0.pow((100.0 * (midi - 69) + offset[mod12(midi)] - offset[9]) / 1200)
    private val spelling = makeNames()
    private fun makeNames(): Array<String> {
        if (temper == Temper.EQUAL) return sharp.copyOf()
        val names = (if ('♭' in key || key == "F" || (isMinor && key in listOf("C","G","D"))) flat else sharp).copyOf()
        val first = letters.indexOf(key[0])
        val diatonic = if (isMinor) intArrayOf(0,2,3,5,7,8,10) else naturals
        for(i in 0..6) {
            val letter = (first + i) % 7
            val p = (root + diatonic[i]) % 12
            val difference = mod12(p - naturals[letter] + 6) - 6
            names[p] = letters[letter].toString() +
                (if (difference < 0) "♭" else "♯").repeat(abs(difference))
        }
        return names
    }
    fun noteName(midi: Int): String {
        val n = spelling[mod12(midi)]
        val alter = n.count { it == '♯' } - n.count { it == '♭' }
        return n + (Math.floorDiv(midi - alter,12) - 1)
    }
    fun pitch(f: Double, previous: Int? = null): Pitch {
        require(f.isFinite() && f > 0)
        val m = (69 + 12 * log2(f / 442)).roundToInt()
        var best = (m-2..m+2).minBy { abs(cents(f / hz(it))) }
        if (previous != null && abs(cents(f/hz(previous))) < abs(cents(f/hz(best))) + 3) best = previous
        return Pitch(noteName(best), best, f, hz(best), cents(f/hz(best)))
    }
    companion object {
        private const val letters = "CDEFGAB"
        private val naturals = intArrayOf(0,2,4,5,7,9,11)
        private val sharp = arrayOf("C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B")
        private val flat = arrayOf("C","D♭","D","E♭","E","F","G♭","G","A♭","A","B♭","B")
        val keys = listOf("C","C♯","D♭","D","D♯","E♭","E","F","F♯","G♭","G","G♯","A♭","A","A♯","B♭","B","C♭")
        private fun pc(key: String) = mod12(naturals[letters.indexOf(key[0])] +
            (if ('♯' in key) 1 else if ('♭' in key) -1 else 0))
        private val major = doubleArrayOf(1.0,25/24.0,9/8.0,6/5.0,5/4.0,4/3.0,25/18.0,1.5,25/16.0,5/3.0,9/5.0,15/8.0)
        private val naturalMinor = doubleArrayOf(1.0,27/25.0,9/8.0,6/5.0,5/4.0,4/3.0,36/25.0,1.5,8/5.0,5/3.0,9/5.0,15/8.0)
        fun cents(r: Double) = 1200.0 * log2(r)
        private fun mod12(i: Int) = (i%12+12)%12
        private val nums = intArrayOf(1,16,9,6,5,4,45,3,8,5,16,15)
        private val dens = intArrayOf(1,15,8,5,4,3,32,2,5,3,9,8)
        private val names = arrayOf("同度","小二度","大二度","小三度","大三度","纯四度","增四度","纯五度","小六度","大六度","小七度","大七度")
        private val compound = arrayOf("纯八度","小九度","大九度","小十度","大十度","纯十一度","增十一度","纯十二度","小十三度","大十三度","小十四度","大十四度")
        // The interval identity and its reference are independent of the note-name table.
        fun spans(a: Double, b: Double): List<Span> {
            val r = max(a,b) / min(a,b)
            val steps = (12*log2(r)).roundToInt()
            val oct = steps/12
            val i = steps%12
            fun make(n: Int, d: Int, alt: Boolean): Span {
                var top = n shl oct
                var bottom = d
                while (bottom%2==0 && top%2==0) { bottom/=2; top/=2 }
                val simple = if (alt) "减五度" else names[i]
                val name = when(oct) {
                    0 -> simple
                    1 -> if (alt) "减十二度" else compound[i]
                    else -> if (i==0) "${oct}个八度" else "${oct}个八度＋$simple"
                }
                return Span(name,"$top∶$bottom",cents(r*bottom/top))
            }
            val span = make(nums[i],dens[i],false)
            return if (i==6) listOf(span,make(64,45,true)) else listOf(span)
        }
    }
}
