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

private val levelNames=listOf("静音","弱","次强","强")
fun flipAccent(r:Rhythm,i:Int){
    val next=r.accents.toMutableList()
    next[i]=(next[i]+3)%4
    Studio.change(r.copy(accents=next))
}

@Composable fun BeatPanel(h:Dp,go:(Page)->Unit){
    val ctx=LocalContext.current
    val c=Ink.current
    val r=Studio.rhythm
    val on=Studio.running==Play.PLAYING
    val stopped=Studio.running==Play.OFF
    val tick=Studio.tick
    val silent=tick?.silent==true && r.gaps
    val obscure=silent && r.hide
    val tempo=r.bpmAt(tick?.pos?.bar?:0)
    val small=h<320.dp
    val mini=h<283.dp
    val tap=remember{Tapper()}
    var last by remember{mutableLongStateOf(0)}
    LaunchedEffect(last){ if(last>0){kotlinx.coroutines.delay(3200);last=0} }
    fun change(n:Int){Studio.change(r.copy(bpm=n.coerceIn(20,400)))}
    fun command(verb:String){BeatService.send(ctx,verb)}
    BoxWithConstraints(Modifier.fillMaxWidth().heightIn(min=h).clip(RoundedCornerShape(26.dp)).background(c.surface)){
        val narrow=maxWidth<340.dp
        val pad=if(narrow)12.dp else 18.dp
        Column(Modifier.fillMaxWidth().heightIn(min=h).padding(horizontal=pad,vertical=if(mini)5.dp else if(small)9.dp else 14.dp),
            verticalArrangement=Arrangement.SpaceBetween){
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                Row(Modifier.weight(1f).heightIn(min=44.dp).clip(RoundedCornerShape(14.dp)).hit("拍号和节拍设置"){go(Page.RHYTHM)},
                    verticalAlignment=Alignment.CenterVertically){
                    Symbol("beat",c.green,21);Spacer(Modifier.width(7.dp))
                    Txt("节拍器",if(narrow)15 else 17,c.ink,Bold)
                    Spacer(Modifier.width(9.dp))
                    Txt(r.meter,15,c.green,Bold)
                    Symbol("down",c.green,17)
                }
                ButtonPill("设置",{go(Page.RHYTHM)},style=2,glyph="tune",font=13,access="节拍与训练设置")
            }
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                Column(Modifier.weight(1f).clip(RoundedCornerShape(14.dp)).hit("直接输入速度"){go(Page.BPM)}){
                    Row(verticalAlignment=Alignment.CenterVertically){
                        Txt(tempo.toString(),if(narrow)35 else if(small)39 else if(h>410.dp)60 else 48,c.ink,Bold)
                        Spacer(Modifier.width(7.dp))
                        Txt("BPM",if(narrow)12 else 14,c.sub,Semi,Modifier.padding(top=16.dp))
                    }
                    if(!mini)Txt(r.label+" / 拍",12,c.sub)
                }
                ButtonPill("",{change(r.bpm-1)},Modifier.width(48.dp),style=2,glyph="minus",access="速度减一")
                Spacer(Modifier.width(7.dp))
                ButtonPill("",{change(r.bpm+1)},Modifier.width(48.dp),style=2,glyph="plus",access="速度加一")
            }
            Slider(value=r.bpm.toFloat(),onValueChange={change(it.roundToInt())},valueRange=20f..400f,
                modifier=Modifier.fillMaxWidth().height(48.dp).semantics{contentDescription="起始速度"},
                colors=SliderDefaults.colors(thumbColor=c.green,activeTrackColor=c.green,inactiveTrackColor=c.line))
            val b=tick?.pos?.beat?:0
            val chunk=if(narrow)7 else 9
            val begin=if(r.count<=chunk || obscure)0 else (b/chunk)*chunk
            val lastVisible=min(begin+chunk,r.count)
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,
                horizontalArrangement=Arrangement.spacedBy(5.dp)){
                for (i in begin until lastVisible){
                    val current=on && !obscure && b==i
                    val level=if(r.split==Split.GROUP && !r.groupStart(i))0 else r.accents[i]
                    val label=(i+1).toString()
                    val fg=if(current)c.onGreen else when(level){3,2->c.green;else->c.sub}
                    val bg=when{current->c.green;level>=2->c.tint;else->c.paper}
                Box(Modifier.weight(1f).height(if(mini)34.dp else if(small)40.dp else if(h>410.dp)58.dp else 46.dp).clip(RoundedCornerShape(12.dp))
                        .background(bg).hit("第$label"+"拍，"+levelNames[level]){flipAccent(r,i)},
                        contentAlignment=Alignment.Center){
                        Column(horizontalAlignment=Alignment.CenterHorizontally){
                            Txt(if(level==0)"×" else label,if(small)14 else 16,fg,if(level>=2 || current)Bold else FontWeight.Normal)
                            Row(Modifier.height(6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(2.dp)){
                                repeat(level){Box(Modifier.size(3.dp).background(fg,CircleShape))}
                            }
                        }
                    }
                }
            }
            val detail=when{
                obscure->"静音练习中"
                else->listOfNotNull(
                    if(tick!=null && !stopped)"第 ${tick.pos.bar+1} 小节" else null,
                    if(silent)"静音" else if(r.gaps)"响 ${r.onBars} / 静 ${r.offBars}" else null,
                    if(r.ramp)"提速至 ${max(r.target,r.bpm)}" else null,
                    if(!r.ramp)r.split.label else null,
                    if(!r.ramp && !r.gaps)r.voice.title else null,
                    if(mini)r.label+" / 拍" else if(stopped && !r.ramp && !r.gaps)"点拍格改重音" else null
                ).joinToString("  ·  ")
            }
            Txt(detail,if(mini)11 else 12,if(silent)c.gold else c.sub,mod=Modifier.fillMaxWidth().padding(vertical=if(mini)2.dp else 4.dp),center=true)
            Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp),verticalAlignment=Alignment.CenterVertically){
                ButtonPill(if(last>0)"再点" else "测速",{
                    val t=SystemClock.elapsedRealtime()
                    tap.tap(t)?.let{change(it)}
                    last=t
                },Modifier.width(if(narrow)68.dp else 90.dp),style=0,glyph=if(narrow)"" else "tap",font=13,access="点击测速")
                if(!stopped)ButtonPill("",{command(BeatService.STOP)},Modifier.width(48.dp),2,"stop",access="停止节拍")
                val verb=if(on)"暂停" else if(stopped)"开始" else "继续"
                ButtonPill(verb+"节拍",{command(if(on)BeatService.PAUSE else BeatService.GO)},
                    Modifier.weight(1f).heightIn(min=if(small)46.dp else 53.dp),style=1,glyph=if(narrow && !stopped)"" else if(on)"pause" else "play",font=if(narrow)13 else 16)
            }
        }
    }
}
