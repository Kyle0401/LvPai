package cn.lvpai.practice

import android.os.SystemClock
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import androidx.compose.ui.window.*
import kotlin.math.*

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.view.WindowCompat

class MainActivity:ComponentActivity(){
    private val input by lazy{Input(applicationContext)}
    private var active=false
    private val permission=registerForActivityResult(ActivityResultContracts.RequestPermission()){granted->
        if(granted && active)input.start()
        else if(!granted)Studio.message="调音需要麦克风权限。可在应用设置中允许录音，节拍器仍能单独使用。"
    }
    private fun mic(){
        if(Studio.microphone)input.stop()
        else if(checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED)input.start()
        else permission.launch(Manifest.permission.RECORD_AUDIO)
    }
    override fun onStart(){ super.onStart();active=true }
    override fun onStop(){active=false;input.stop();super.onStop()}
    override fun onCreate(savedInstanceState:Bundle?){
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Studio.load(this)
        if(savedInstanceState==null)Studio.selectMode(PitchMode.SINGLE)
        setContent{
            val night=isSystemInDarkTheme()
            val awake=Studio.microphone || Studio.running==Play.PLAYING
            SideEffect{
                WindowCompat.getInsetsController(window,window.decorView).apply{
                    isAppearanceLightStatusBars=!night
                    isAppearanceLightNavigationBars=!night
                }
                if(awake)window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            val palette=if(night) Night else Day
            val scheme=if(night)darkColorScheme(primary=palette.green,onPrimary=palette.onGreen,
                surface=palette.surface,onSurface=palette.ink,secondary=palette.gold)
            else lightColorScheme(primary=palette.green,onPrimary=palette.onGreen,
                surface=palette.surface,onSurface=palette.ink,secondary=palette.gold)
            CompositionLocalProvider(Ink provides palette){
                MaterialTheme(colorScheme=scheme){
                    Home(::mic)
                    Studio.message?.let{message->
                        AlertDialog(onDismissRequest={Studio.message=null},
                            title={Text("律拍")},text={Text(message)},
                            confirmButton={TextButton(onClick={Studio.message=null}){Text("知道了")}},
                            dismissButton={if(message.contains("麦克风"))TextButton(onClick={
                                Studio.message=null
                                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                            }){Text("应用设置")}})
                    }
                }
            }
        }
    }
}

data class Palette(val paper:Color,val surface:Color,val ink:Color,val sub:Color,val line:Color,
    val green:Color,val onGreen:Color,val tint:Color,val gold:Color,val warm:Color)
val Day=Palette(Color(0xFFF2F5F2),Color(0xFFFFFFFF),Color(0xFF112F30),Color(0xFF506B69),Color(0xFFD6E3DF),
    Color(0xFF006E5F),Color.White,Color(0xFFE0F2EC),Color(0xFFA14D19),Color(0xFFFFEBD6))
val Night=Palette(Color(0xFF0C191A),Color(0xFF142627),Color(0xFFECF7F3),Color(0xFFA1BEBB),Color(0xFF304B48),
    Color(0xFF6DE3BF),Color(0xFF062E27),Color(0xFF1E403B),Color(0xFFFFB571),Color(0xFF472F23))
val Ink=staticCompositionLocalOf{Day}
val Semi=FontWeight.SemiBold
val Bold=FontWeight.Bold
const val CREDIT="开发者  Kyle/林俊烨"

@Composable fun Txt(value:String, size:Int=14, color:Color=Ink.current.ink,
    weight:FontWeight=FontWeight.Normal,mod:Modifier=Modifier,lines:Int=1,center:Boolean=false){
    Text(value,mod,color, fontSize=size.sp,fontWeight=weight,maxLines=lines,
        lineHeight=(size*1.28f).sp,textAlign=if(center)TextAlign.Center else TextAlign.Start,
        overflow=TextOverflow.Ellipsis)
}
fun Modifier.hit(label:String,click:()->Unit)=this.clickable(role=Role.Button,onClickLabel=label,onClick=click)
    .semantics(mergeDescendants=true){contentDescription=label}

@Composable fun ButtonPill(label:String,click:()->Unit,mod:Modifier=Modifier, style:Int=0,
    glyph:String="",font:Int=14,access:String=label){
    val c=Ink.current
    val fg=when(style){1->c.onGreen;2->c.ink;3->c.gold;else->c.green}
    val bg=when(style){1->c.green;2->c.paper;3->c.warm;else->c.tint}
    Row(mod.heightIn(min=44.dp).clip(RoundedCornerShape(24.dp)).background(bg).hit(access,click)
        .padding(horizontal=12.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center){
        if(glyph.isNotEmpty()){
            Symbol(glyph,fg,18)
            if(label.isNotEmpty())Spacer(Modifier.width(6.dp))
        }
        if(label.isNotEmpty()) Txt(label,font,fg,Semi,mod=Modifier.weight(1f,fill=false))
    }
}

@Composable fun Symbol(kind:String,col:Color,dp:Int=22){
    Canvas(Modifier.size(dp.dp)){
        val u=size.width/24f
        fun line(x:Float,y:Float,x2:Float,y2:Float,w:Float=2f,c:Color=col)=drawLine(c,Offset(x*u,y*u),Offset(x2*u,y2*u),w*u,StrokeCap.Round)
        when(kind){
            "mic"->{
                drawRoundRect(col,Offset(8.5f*u,2*u),Size(7*u,12*u),CornerRadius(3.5f*u),style=Stroke(2*u))
                drawArc(col,0f,180f,false,Offset(5*u,4*u),Size(14*u,14*u),style=Stroke(2*u,cap=StrokeCap.Round))
                line(12f,18f,12f,22f);line(9f,22f,15f,22f)
            }
            "fork"->{
                line(4f,3f,4f,10f,2.6f);line(20f,3f,20f,10f,2.6f)
                drawArc(col,0f,180f,false,Offset(4*u,2*u),Size(16*u,16*u),style=Stroke(2.6f*u,cap=StrokeCap.Round))
                line(12f,18f,12f,22f,2.6f);line(12f,11f,16f,2f,2f,Color(0xFFFFBF75))
                drawCircle(Color(0xFFFFBF75),2.3f*u,Offset(12*u,11*u))
            }
            "down"->{line(6f,9f,12f,15f);line(12f,15f,18f,9f)}
            "play"->drawPath(Path().apply{moveTo(u*6,u*3);lineTo(u*21,u*12);lineTo(u*6,u*21);close()},col)
            "pause"->{line(8f,5f,8f,19f,4f);line(16f,5f,16f,19f,4f)}
            "stop"->drawRoundRect(col,Offset(5*u,5*u),Size(14*u,14*u),CornerRadius(2*u))
            "tune"->{for(i in 0..2){val y=5f+i*7;val x=if(i==1)15f else 8f
                line(3f,y,x-3,y,1.7f);line(x+3,y,21f,y,1.7f)
                drawCircle(col,2.4f*u,Offset(x*u,y*u),style=Stroke(1.8f*u))}}
            "tap"->{
                drawArc(col,192f,156f,false,Offset(2*u,2*u),Size(16*u,14*u),style=Stroke(1.7f*u,cap=StrokeCap.Round))
                line(10f,16f,10f,8f,2.8f);line(5f,14f,11f,21f,2.8f);line(14f,12f,14f,20f,2.7f)
                line(18f,14f,18f,19f,2.8f);line(11f,21f,17f,20f,2.3f)
            }
            "beat"->{line(4f,16f,4f,8f,2.8f);line(9.3f,20f,9.3f,4f,2.8f)
                line(14.6f,17f,14.6f,7f,2.8f);line(20f,14f,20f,10f,2.8f)}
            "minus","plus"->{line(5f,12f,19f,12f,2.4f);if(kind=="plus")line(12f,5f,12f,19f,2.4f)}
        }
    }
}

enum class Page { NONE, TUNE, RHYTHM, BPM, HELP }

@Composable fun Home(mic:()->Unit){
    val c=Ink.current
    var page by rememberSaveable{mutableStateOf(Page.NONE)}
    val go:(Page)->Unit={page=it}
    BoxWithConstraints(Modifier.fillMaxSize().background(c.paper).windowInsetsPadding(WindowInsets.safeDrawing)){
        val layout=HomeLayout(maxWidth.value,maxHeight.value)
        val system=LocalDensity.current
        val density=remember(system,layout.scale){
            Density(system.density*layout.scale,system.fontScale)
        }
        // Scale controls, text, touch targets and the Canvas together. Insets and
        // settings dialogs keep the device's original density.
        CompositionLocalProvider(LocalDensity provides density){
            HomePanels(maxWidth/layout.scale,maxHeight/layout.scale,layout.wide,mic,go)
        }
    }
    if(page!=Page.NONE)Options(page){page=Page.NONE}
}

@Composable private fun HomePanels(maxWidth:Dp,maxHeight:Dp,wide:Boolean,mic:()->Unit,go:(Page)->Unit){
    val c=Ink.current
    val low=maxHeight<480.dp
    val compact=maxWidth<370.dp || maxHeight<700.dp
    val mini=!wide && maxHeight<625.dp
    val hPad=when{wide->14;maxWidth>=600.dp->38;compact->10;else->16}
    val available=maxHeight
    Column(Modifier.fillMaxSize().padding(horizontal=hPad.dp)){
        if(!low)Row(Modifier.fillMaxWidth().height(if(compact)50.dp else 64.dp),
            verticalAlignment=Alignment.CenterVertically){
            Box(Modifier.size(33.dp).clip(RoundedCornerShape(11.dp)).background(Color(0xFF07594F)),contentAlignment=Alignment.Center){
                Symbol("fork",Color.White,24)
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)){
                Txt("律拍",if(compact)18 else 20,c.ink,Bold)
                Txt(CREDIT,if(compact)10 else 11,c.sub)
            }
            Txt("A4 = 442 Hz",if(compact)12 else 14,c.sub,Semi)
            Spacer(Modifier.width(2.dp))
            Box(Modifier.size(44.dp).clip(CircleShape).hit("使用帮助"){go(Page.HELP)},contentAlignment=Alignment.Center){
                Box(Modifier.size(23.dp).border(1.6.dp,c.sub,CircleShape),contentAlignment=Alignment.Center){Txt("?",15,c.sub,Bold)}
            }
        }else Spacer(Modifier.height(5.dp))
        val gap=if(mini)6.dp else if(compact)9.dp else 13.dp
        val content=available-(if(low)5.dp else if(compact)50.dp else 64.dp)-gap*2-2.dp
        if(wide){
            Row(Modifier.fillMaxWidth().weight(1f),horizontalArrangement=Arrangement.spacedBy(gap)){
                Box(Modifier.weight(1f).verticalScroll(rememberScrollState())){
                    TunerPanel((content+gap).coerceAtLeast(290.dp),mic,go)
                }
                Box(Modifier.weight(1f).verticalScroll(rememberScrollState())){
                    BeatPanel((content+gap).coerceAtLeast(285.dp),go)
                }
            }
        }else{
            Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(gap)){
                val tuneHeight=if(mini) (content-266.dp).coerceIn(232.dp,261.dp)
                    else (content*.525f).coerceAtLeast(266.dp)
                TunerPanel(tuneHeight,mic,go)
                BeatPanel((content-tuneHeight).coerceAtLeast(248.dp),go)
            }
        }
        Spacer(Modifier.height(gap))
    }
}
