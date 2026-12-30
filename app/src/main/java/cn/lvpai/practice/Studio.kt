package cn.lvpai.practice

import android.Manifest
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.media.*
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.util.Log
import androidx.compose.runtime.*
import kotlin.concurrent.thread

enum class Play { OFF, PLAYING, PAUSED }

// Each switch has a distinct identity, even for a rapid single → double → single.
class PitchSelection(val mode:PitchMode)

/** No Activity reference is held by the process-wide playback state. */
object Studio {
    private lateinit var prefs:SharedPreferences
    var rhythm by mutableStateOf(Rhythm())
        private set
    @Volatile var audioConfig=Rhythm()
        private set
    var tuning by mutableStateOf(Tuning())
        private set
    var dial by mutableStateOf(false)
        private set
    var selection by mutableStateOf(PitchSelection(PitchMode.SINGLE))
        private set
    var running by mutableStateOf(Play.OFF)
    var tick by mutableStateOf<Tick?>(null)
    var microphone by mutableStateOf(false)
    var audio by mutableStateOf(Sound())
    var message by mutableStateOf<String?>(null)
    @Volatile var lastClick=0L
    fun load(context:Context){
        if(::prefs.isInitialized)return
        prefs=context.applicationContext.getSharedPreferences("practice",Context.MODE_PRIVATE)
        fun v(k:String,d:Int)=prefs.getInt(k,d)
        fun flag(k:String)=prefs.getBoolean(k,false)
        fun list(k:String,default:String)=prefs.getString(k,default)!!.split(",").map{it.toInt()}
        rhythm=runCatching{Rhythm(v("bpm",80),v("n",4),v("d",4),v("unit",1),
            list("group","2,2"),list("accent","3,1,2,1"),Split.entries[v("split",1)],
            Timbre.entries[v("voice",0)],v("vol",70),flag("ramp"),v("every",8),v("inc",4),
            v("target",120),flag("gaps"),v("on",4),v("off",4),flag("hide"))
        }.getOrDefault(Rhythm())
        audioConfig=rhythm
        tuning=runCatching{Tuning(Temper.entries[v("temper",0)],prefs.getString("key","A")!!,flag("minor"))}.getOrDefault(Tuning())
        dial=flag("dial")
    }
    fun change(r:Rhythm){
        if(rhythm==r)return
        rhythm=r
        audioConfig=r
        prefs.edit().putInt("bpm",r.bpm).putInt("n",r.count).putInt("d",r.den).putInt("unit",r.unit)
            .putString("group",r.groups.joinToString(",")).putString("accent",r.accents.joinToString(","))
            .putInt("split",r.split.ordinal).putInt("voice",r.voice.ordinal).putInt("vol",r.volume)
            .putBoolean("ramp",r.ramp).putInt("every",r.every).putInt("inc",r.inc).putInt("target",r.target)
            .putBoolean("gaps",r.gaps).putInt("on",r.onBars).putInt("off",r.offBars).putBoolean("hide",r.hide).apply()
    }
    fun select(t:Tuning){
        tuning=t
        prefs.edit().putInt("temper",t.temper.ordinal).putString("key",t.key).putBoolean("minor",t.minor).apply()
    }
    fun selectMode(mode:PitchMode){
        if(selection.mode==mode)return
        selection=PitchSelection(mode)
        audio=Sound()
    }
    fun switchView(useDial:Boolean){
        dial=useDial
        prefs.edit().putBoolean("dial",useDial).apply()
    }
}

class Input(private val context:Context) {
    private val ui=Handler(Looper.getMainLooper())
    @Volatile private var token=0
    @Volatile private var current:AudioRecord?=null
    fun stop(){
        token++
        Studio.microphone=false
        Studio.audio=Sound()
        runCatching{current?.stop()}
    }
    private fun open():AudioRecord? {
        if(context.checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED)return null
        val audio=context.getSystemService(AudioManager::class.java)
        val raw=audio.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED)=="true"
        val sources=if(raw)listOf(MediaRecorder.AudioSource.UNPROCESSED,MediaRecorder.AudioSource.VOICE_RECOGNITION,MediaRecorder.AudioSource.MIC)
            else listOf(MediaRecorder.AudioSource.VOICE_RECOGNITION,MediaRecorder.AudioSource.MIC)
        for(rate in listOf(48000,44100))for(source in sources){
            val size=AudioRecord.getMinBufferSize(rate,AudioFormat.CHANNEL_IN_MONO,AudioFormat.ENCODING_PCM_16BIT)
            if(size<=0)continue
            val record=runCatching{AudioRecord(source,rate,AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,maxOf(size*2,rate/4))}.getOrNull()?:continue
            if(record.state==AudioRecord.STATE_INITIALIZED)return record
            record.release()
        }
        return null
    }
    fun start(){
        if(Studio.microphone)return
        val session=++token
        Studio.microphone=true
        Studio.audio=Sound()
        thread(name="LvPai analyzer"){
            var record:AudioRecord?=null
            var failure=false
            try{
                Process.setThreadPriority(Process.THREAD_PRIORITY_MORE_FAVORABLE)
                record=open()?:error("Audio input unavailable")
                if(session!=token)return@thread
                current=record
                record.startRecording()
                check(record.recordingState==AudioRecord.RECORDSTATE_RECORDING)
                var selected=Studio.selection
                var analyser=PitchEngine(record.sampleRate,selected.mode)
                val pcm=ShortArray(analyser.hop)
                while(session==token){
                    val request=Studio.selection
                    if(request!==selected){
                        // Keep AudioRecord running but discard the old mode's FFT and pitch history.
                        analyser=PitchEngine(record.sampleRate,request.mode)
                        selected=request
                    }
                    val n=record.read(pcm,0,pcm.size,AudioRecord.READ_BLOCKING)
                    if(n<=0){if(session==token)error("Audio input stopped: $n");break}
                    if(n<4 || request!==Studio.selection)continue
                    val s=analyser.accept(pcm,n,SystemClock.elapsedRealtime()-Studio.lastClick in 0L..175L)
                    if(session==token)ui.post{
                        if(session==token && request===Studio.selection)Studio.audio=s
                    }
                }
            }catch(e:Exception){
                if(session==token){failure=true;Log.w("LvPai","Input unavailable",e)}
            }finally{
                runCatching{record?.stop()};record?.release()
                if(current===record)current=null
                ui.post{if(session==token){
                    Studio.microphone=false;Studio.audio=Sound()
                    if(failure)Studio.message="麦克风暂时不可用。请检查系统麦克风开关和其他录音应用后重试。"
                }}
            }
        }
    }
}
