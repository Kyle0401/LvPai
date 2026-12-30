package cn.lvpai.practice

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.*
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import kotlin.math.*

/** Debug APK only. Render the app's live measurements from known non-musical test signals. */
class SignalCheckActivity:ComponentActivity(){
    override fun onCreate(bundle:Bundle?){
        super.onCreate(bundle)
        enableEdgeToEdge()
        Studio.load(this)
        Studio.select(Tuning(Temper.JUST,"A"))
        Studio.selectMode(PitchMode.DOUBLE_STOP)
        val f=442.0*2.0.pow(-3.0/1200)
        val g=552.5*2.0.pow(5.0/1200)
        val signals=PitchMode.entries.associateWith{mode->
            val engine=PitchEngine(48000,mode)
            var sound=Sound()
            repeat(14){n->
                sound=engine.accept(ShortArray(engine.hop){i->
                    val t=2*PI*(n*engine.hop+i)/48000.0
                    (7000*(sin(t*f)+sin(t*g)+.35*sin(t*f*2)+.37*sin(t*g*2))).toInt().toShort()
                })
            }
            sound
        }
        fun load(s:Sound){
            Studio.microphone=s.lo>0
            Studio.audio=s
        }
        load(signals.getValue(Studio.selection.mode))
        setContent{
            val sound=signals.getValue(Studio.selection.mode)
            LaunchedEffect(Studio.selection){if(Studio.microphone)load(sound)}
            val night=isSystemInDarkTheme()
            val c=if(night)Night else Day
            CompositionLocalProvider(Ink provides c){
                MaterialTheme(colorScheme=if(night)darkColorScheme(primary=c.green,onPrimary=c.onGreen) else lightColorScheme(primary=c.green,onPrimary=c.onGreen)){
                    Home{load(if(Studio.microphone)Sound() else sound)}
                }
            }
        }
    }
    override fun onStop(){
        super.onStop()
        Studio.microphone=false
        Studio.audio=Sound()
    }
}
