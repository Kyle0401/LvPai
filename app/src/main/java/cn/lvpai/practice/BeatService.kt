package cn.lvpai.practice

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.*
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.*
import android.os.Process
import android.util.Log
import kotlin.concurrent.thread

/** Playback owns its clock even when the Activity is recreated or not visible. */
class BeatService:Service() {
    private val ui=Handler(Looper.getMainLooper())
    private val attrs=AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    private val manager by lazy{getSystemService(AudioManager::class.java)}
    private lateinit var session:MediaSession
    private lateinit var wake:PowerManager.WakeLock
    private val focus by lazy {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attrs).setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener({v->if(v<0)pause()},ui).build()
    }
    private var player:Output?=null
    private var description=""
    override fun onBind(intent:Intent?)=null
    override fun onCreate(){
        super.onCreate()
        Studio.load(this)
        wake=getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK,"LvPai:beat")
        wake.setReferenceCounted(false)
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CH,"节拍器播放",NotificationManager.IMPORTANCE_LOW).apply{
                setSound(null,null);enableVibration(false);setShowBadge(false)
            })
        session=MediaSession(this,"LvPai")
        session.setCallback(object:MediaSession.Callback(){
            override fun onPause()=pause()
            override fun onPlay()=start()
            override fun onStop()=finishBeats()
            override fun onCustomAction(action:String,extras:Bundle?){if(action==STOP)finishBeats()}
        },ui)
    }
    override fun onStartCommand(intent:Intent?,flags:Int,startId:Int):Int{
        when(intent?.action){
            GO->start()
            PAUSE->pause()
            else->finishBeats()
        }
        return START_NOT_STICKY
    }
    private fun start(){
        if(Studio.running==Play.PLAYING)return
        try{
            Studio.running=Play.PLAYING
            session.isActive=true
            refresh(true)
            if(manager.requestAudioFocus(focus)!=AudioManager.AUDIOFOCUS_REQUEST_GRANTED){
                Studio.message="正在通话或其他应用占用音频，请稍后再试。"
                finishBeats();return
            }
            if(!wake.isHeld)wake.acquire()
            if(player==null)player=Output().also{it.begin()}
            else player?.resume()
        }catch(e:Exception){ fail(e) }
    }
    private fun fail(e:Exception){
        Log.e("LvPai","Playback error",e)
        Studio.message="节拍播放失败，请确认音频输出设备后重试。"
        finishBeats()
    }
    private fun pause(){
        if(Studio.running!=Play.PLAYING)return
        Studio.running=Play.PAUSED
        player?.pause()
        manager.abandonAudioFocusRequest(focus)
        if(wake.isHeld)wake.release()
        refresh(true)
        stopForeground(STOP_FOREGROUND_DETACH)
    }
    private fun finishBeats(){
        player?.shutdown();player=null
        if(wake.isHeld)wake.release()
        manager.abandonAudioFocusRequest(focus)
        Studio.running=Play.OFF;Studio.tick=null;Studio.lastClick=0L
        session.isActive=false
        stopForeground(STOP_FOREGROUND_REMOVE)
        getSystemService(NotificationManager::class.java).cancel(ID)
        stopSelf()
    }
    override fun onDestroy(){
        if(Studio.running!=Play.OFF)finishBeats()
        session.release()
        super.onDestroy()
    }
    private fun action(verb:String):PendingIntent {
        val i=Intent(this,BeatService::class.java).setAction(verb)
        return if(verb==GO)PendingIntent.getForegroundService(this,0,i,PendingIntent.FLAG_IMMUTABLE)
        else PendingIntent.getService(this,0,i,PendingIntent.FLAG_IMMUTABLE)
    }
    @Suppress("DEPRECATION")
    private fun refresh(force:Boolean){
        val r=Studio.rhythm
        val playing=Studio.running==Play.PLAYING
        val text="${r.bpmAt(Studio.tick?.pos?.bar?:0)} BPM  ·  ${r.meter}  ·  ${r.voice.title}"
        if(!force && text==description)return
        description=text
        val open=PendingIntent.getActivity(this,0,Intent(this,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
        session.setSessionActivity(open)
        session.setMetadata(MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE,text)
            .putString(MediaMetadata.METADATA_KEY_ARTIST,if(playing)"律拍 · 节拍器" else "律拍 · 已暂停").build())
        session.setPlaybackState(PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_STOP or PlaybackState.ACTION_PLAY_PAUSE)
            .addCustomAction(STOP,"停止",android.R.drawable.ic_menu_close_clear_cancel)
            .setState(if(playing)PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,PlaybackState.PLAYBACK_POSITION_UNKNOWN,if(playing)1f else 0f)
            .build())
        val note=Notification.Builder(this,CH).setSmallIcon(R.drawable.notification)
            .setContentTitle(if(playing)"律拍 · 节拍器" else "律拍 · 已暂停")
            .setContentText(text).setContentIntent(open).setDeleteIntent(action(STOP))
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOnlyAlertOnce(true).setOngoing(playing)
            .setShowWhen(false)
            .addAction(if(playing)android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                if(playing)"暂停" else "继续",action(if(playing)PAUSE else GO))
            .addAction(android.R.drawable.ic_menu_close_clear_cancel,"停止",action(STOP))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0,1))
            .build()
        if(playing && force){
            if(Build.VERSION.SDK_INT>=29)startForeground(ID,note,ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            else startForeground(ID,note)
        }else getSystemService(NotificationManager::class.java).notify(ID,note)
    }

    private inner class Output {
        @Volatile private var ended=false
        @Volatile private var waiting=false
        private val signal=Object()
        fun shutdown(){ended=true;resume()}
        fun pause(){waiting=true}
        fun resume(){synchronized(signal){waiting=false;signal.notifyAll()}}
        fun begin(){
            thread(name="LvPai playback"){
                var track:AudioTrack?=null
                try{
                    Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
                    val rate=manager.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)?.toIntOrNull()
                        ?.takeIf{it==44100 || it==48000}?:48000
                    val minimum=AudioTrack.getMinBufferSize(rate,AudioFormat.CHANNEL_OUT_MONO,AudioFormat.ENCODING_PCM_16BIT)
                    val output=AudioTrack.Builder().setAudioAttributes(attrs)
                        .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                        .setTransferMode(AudioTrack.MODE_STREAM)
                        .setBufferSizeInBytes(maxOf(minimum*2,rate/10)).build()
                    track=output
                    check(output.state==AudioTrack.STATE_INITIALIZED)
                    val engine=Renderer(rate)
                    val chunk=ShortArray(rate/100)
                    val events=ArrayDeque<Tick>()
                    var lastHead=0L
                    var wrap=0L
                    output.play()
                    while(!ended){
                        if(waiting){
                            output.pause()
                            synchronized(signal){while(waiting && !ended)signal.wait()}
                            if(ended)break
                            output.play()
                        }
                        val settings=Studio.audioConfig
                        engine.fill(chunk,settings){events.addLast(it)}
                        var written=0
                        while(!ended && written<chunk.size){
                            val n=output.write(chunk,written,chunk.size-written,AudioTrack.WRITE_BLOCKING)
                            if(n<=0)error("Output write failed: $n")
                            written+=n
                        }
                        val head=output.playbackHeadPosition.toLong() and 0xffffffffL
                        if(head<lastHead)wrap+=0x100000000L
                        lastHead=head
                        while(events.isNotEmpty() && events.first().sample<=head+wrap){
                            val e=events.removeFirst()
                            if(e.level!=0 && settings.volume>0)Studio.lastClick=SystemClock.elapsedRealtime()
                            if(e.pos.sub==0)ui.post {
                                if(player===this@Output && Studio.running==Play.PLAYING){
                                    Studio.tick=e
                                    refresh(false)
                                }
                            }
                        }
                    }
                }catch(e:Exception){
                    if(!ended)ui.post{if(player===this@Output)fail(e)}
                }finally{
                    runCatching{track?.pause();track?.flush()}
                    track?.release()
                }
            }
        }
    }
    companion object {
        const val GO="cn.lvpai.START"
        const val PAUSE="cn.lvpai.PAUSE"
        const val STOP="cn.lvpai.STOP"
        private const val CH="beats"
        private const val ID=442
        fun send(ctx:Context,verb:String){
            val intent=Intent(ctx,BeatService::class.java).setAction(verb)
            try{
                if(verb==GO)ctx.startForegroundService(intent) else ctx.startService(intent)
            }catch(_:RuntimeException){Studio.message="无法启动音频服务，请回到应用内重试。"}
        }
    }
}
