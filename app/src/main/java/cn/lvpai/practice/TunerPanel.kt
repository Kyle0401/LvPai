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

@Composable fun TunerPanel(h:Dp,mic:()->Unit,go:(Page)->Unit){
    val c=Ink.current
    val tuning=Studio.tuning
    val active=Studio.microphone
    val dial=Studio.dial
    val selection=Studio.selection
    val doubleStop=selection.mode==PitchMode.DOUBLE_STOP
    val small=h<325.dp
    BoxWithConstraints(Modifier.fillMaxWidth().heightIn(min=h).clip(RoundedCornerShape(26.dp)).background(c.surface)){
        val narrow=maxWidth<335.dp
        val pad=if(narrow)12.dp else 18.dp
        val panelWidth=maxWidth
        val stacked=doubleStop && panelWidth-pad*2 < 268.dp*maxOf(1f,LocalDensity.current.fontScale)
        val footerExtra=if(stacked)48.dp else 0.dp
        val meterHeight=(h-footerExtra-(if(small)112.dp else 140.dp)).coerceAtLeast(110.dp)
        Column(Modifier.fillMaxWidth().heightIn(min=h).padding(horizontal=pad,vertical=if(h<265.dp)5.dp else if(small)10.dp else 14.dp),
            verticalArrangement=Arrangement.SpaceBetween){
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                Row(Modifier.weight(1f).heightIn(min=44.dp).clip(RoundedCornerShape(10.dp)).hit("选择律制和调性"){go(Page.TUNE)},
                    verticalAlignment=Alignment.CenterVertically){
                    Txt(tuning.title,if(narrow)15 else 17,c.ink,Bold,Modifier.weight(1f,false))
                    Spacer(Modifier.width(2.dp));Symbol("down",c.sub,18)
                }
                ButtonPill(if(active)"调音中" else "开启调音",mic,style=if(active)0 else 1,glyph="mic",
                    font=if(narrow)12 else 14,access=if(active)"关闭调音" else "开启调音")
            }
            val s=Studio.audio
            var lastLo by remember(tuning,selection){mutableStateOf<Int?>(null)}
            var lastHi by remember(tuning,selection){mutableStateOf<Int?>(null)}
            val lo=if(s.lo>0)tuning.pitch(s.lo,lastLo) else null
            val hi=if(doubleStop && s.hi>0)tuning.pitch(s.hi,lastHi) else null
            SideEffect{lastLo=lo?.midi;lastHi=hi?.midi}
            if(lo!=null && hi!=null){
                Duo(lo,hi,dial,meterHeight,small,narrow)
            }else{
                val value=lo?.cents
                val col=if(value==null)c.sub else indicator(value)
                Column(Modifier.fillMaxWidth().heightIn(min=meterHeight),horizontalAlignment=Alignment.CenterHorizontally,
                    verticalArrangement=Arrangement.Center){
                    val arcH=minOf(meterHeight*.61f,panelWidth*.32f)
                    Box(Modifier.fillMaxWidth().height(arcH),contentAlignment=Alignment.BottomCenter){
                        ArcMeter(value,50,c)
                        if(lo!=null) Txt(lo.note, if(small)38 else if(h>420.dp)60 else 48, c.ink,Bold)
                        else Row(Modifier.padding(bottom=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp)){
                            repeat(9){i->
                                val base=listOf(9,15,21,12,27,17,12,19,8)[i]
                                val level=if(active)(s.level*40).coerceIn(.1,1.3) else 0.0
                                Box(Modifier.width(4.dp).height((base*(if(active).55+level else 1.0)).dp)
                                    .clip(CircleShape).background(if(active)c.green else c.line))
                            }
                        }
                    }
                    Spacer(Modifier.height(if(small)3.dp else 7.dp))
                    if(lo!=null){
                        Txt(delta(lo.cents),if(small)18 else 23,col,Bold)
                        Txt("${fmt(lo.hz,2)} Hz    /    目标 ${fmt(lo.target,2)} Hz",if(narrow)11 else 13,c.sub)
                        if(doubleStop)Txt("已识别一个音，等待第二个音",12,c.sub)
                    }else{
                        Txt(if(active)"等待琴声" else "调音未开启",if(small)17 else 20,c.ink,Semi)
                        val hint=when {
                            doubleStop && active -> "请同时持续演奏两个音"
                            doubleStop -> "开启后同时识别两个音"
                            active -> "请持续演奏一个音"
                            else -> "开启后只识别一个音"
                        }
                        Txt(hint,if(narrow)12 else 13,c.sub)
                    }
                }
            }
            Column(Modifier.fillMaxWidth(),verticalArrangement=Arrangement.spacedBy(4.dp)){
                if(stacked)ViewSwitch(dial)
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                    if(doubleStop && !stacked)ViewSwitch(dial)
                    else Txt("识别模式",if(narrow)12 else 14,c.sub,Semi,Modifier.weight(1f,false))
                    Spacer(Modifier.weight(1f))
                    Row(Modifier.clip(CircleShape).background(c.paper).padding(3.dp)){
                        Segment("单音",!doubleStop){ Studio.selectMode(PitchMode.SINGLE) }
                        Segment("双音",doubleStop){ Studio.selectMode(PitchMode.DOUBLE_STOP) }
                    }
                }
            }
        }
    }
}

@Composable private fun ViewSwitch(dial:Boolean){
    Row(Modifier.clip(CircleShape).background(Ink.current.paper).padding(3.dp)){
        Segment("双刻度",!dial,secondary=true){ Studio.switchView(false) }
        Segment("音程表盘",dial,secondary=true){ Studio.switchView(true) }
    }
}

@Composable private fun Segment(label:String,on:Boolean,secondary:Boolean=false,click:()->Unit){
    val c=Ink.current
    val background=when { !on -> Color.Transparent; secondary -> c.tint; else -> c.green }
    val foreground=when { !on -> c.sub; secondary -> c.green; else -> c.onGreen }
    Box(Modifier.sizeIn(minWidth=48.dp,minHeight=38.dp).clip(CircleShape).background(background)
        .semantics{selected=on}.hit(label,click).padding(horizontal=if(secondary)9.dp else 13.dp),
        contentAlignment=Alignment.Center){
        Txt(label,if(secondary)13 else 14,foreground,Semi)
    }
}

@Composable private fun indicator(v:Double)=if(abs(v)<3.05)Ink.current.green else Ink.current.gold

@Composable private fun Duo(lo:Pitch,hi:Pitch,dial:Boolean,h:Dp,small:Boolean,narrow:Boolean){
    val c=Ink.current
    val spans=Tuning.spans(lo.hz,hi.hz)
    val span=spans.first()
    Column(Modifier.fillMaxWidth().heightIn(min=h).padding(vertical=4.dp),
        verticalArrangement=Arrangement.SpaceEvenly,horizontalAlignment=Alignment.CenterHorizontally){
        if(!dial){
            for(p in listOf(lo,hi)){
                val col=indicator(p.cents)
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                        Txt(p.note,if(small)23 else if(h>350.dp)42 else 30,c.ink,Bold)
                    Spacer(Modifier.width(8.dp))
                    Txt(fmt(p.hz,2)+" Hz",if(narrow)11 else 12,c.sub)
                    Spacer(Modifier.weight(1f))
                    Txt(delta(p.cents),if(small || narrow)15 else if(h>350.dp)23 else 18,col,Bold)
                }
                Canvas(Modifier.fillMaxWidth().height(if(small)16.dp else if(h>350.dp)31.dp else 23.dp).padding(horizontal=4.dp)){
                    val x=size.width/2
                    drawRoundRect(c.tint,Offset(x-size.width*.03f,0f),Size(size.width*.06f,size.height),CornerRadius(4.dp.toPx()))
                    for(i in 0..40){
                        val tx=size.width*i/40
                        val d=when{ i==20->.48f;i%4==0->.35f;else->.17f }*size.height
                        drawLine(if(i%4==0)c.sub else c.line,Offset(tx,size.height/2-d),Offset(tx,size.height/2+d),1.dp.toPx())
                    }
                    val marker=x+size.width*(p.cents.coerceIn(-50.0,50.0)/100).toFloat()
                    drawLine(col,Offset(marker,2.dp.toPx()),Offset(marker,size.height-2.dp.toPx()),4.dp.toPx(),StrokeCap.Round)
                }
            }
        }else{
            if(spans.size==1){
                Box(Modifier.fillMaxWidth().height(h*.47f),contentAlignment=Alignment.BottomCenter){
                    ArcMeter(span.cents,25,c)
                    Txt(span.name+"  "+span.ratio,if(small)15 else 20,c.ink,Bold)
                }
                Txt(delta(span.cents,true),if(small)20 else 25,indicator(span.cents),Bold)
            }
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(13.dp)).background(c.paper).padding(vertical=5.dp)){
                listOf(lo,hi).forEach{p->
                    Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally){
                        Txt(p.note+"  "+fmt(p.hz,1)+" Hz",if(narrow)12 else 14,c.ink,Semi)
                        Txt(delta(p.cents),if(narrow)13 else 15,indicator(p.cents),Bold)
                    }
                }
            }
        }
        if(!dial || spans.size>1) for(s in spans){
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(if(abs(s.cents)<3.05)c.tint else c.warm).padding(horizontal=10.dp,vertical=if(small)5.dp else 8.dp),
                verticalAlignment=Alignment.CenterVertically){
                val col=indicator(s.cents)
                Txt(s.name+"  "+s.ratio,if(narrow)12 else 14,col,Semi,Modifier.weight(1f))
                Txt(delta(s.cents,true),if(small || narrow)14 else 17,col,Bold)
            }
        }
    }
}

@Composable private fun ArcMeter(value:Double?,range:Int,c:Palette){
    Canvas(Modifier.fillMaxSize()){
        val r=min(size.width*.493f,size.height*1.54f)
        val center=Offset(size.width/2,r+9.dp.toPx())
        val a=Rect(center,r)
        val arc=Stroke(width=8.dp.toPx(),cap=StrokeCap.Round)
        drawArc(c.line,-150f,120f,false,a.topLeft,a.size,style=arc)
        drawArc(c.green,-94f,8f,false,a.topLeft,a.size,style=arc)
        fun point(deg:Float,radius:Float):Offset{
            val t=deg*PI/180
            return center+Offset((sin(t)*radius).toFloat(),(-cos(t)*radius).toFloat())
        }
        val paint=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply{
            color=c.sub.toArgb();textSize=11.dp.toPx();textAlign=android.graphics.Paint.Align.CENTER
        }
        for(i in -20..20){
            val angle=i*3f
            val major=i%5==0
            drawLine(if(major)c.sub else c.line,point(angle,r-8.dp.toPx()),
                point(angle,r-(if(major)17 else 13).dp.toPx()),(if(major)1.5.dp else 1.dp).toPx(),StrokeCap.Round)
            // On short landscapes keep the ticks and leave the label area to the note.
            if(i%10==0 && size.height>=102.dp.toPx()){
                val p=point(angle,r-31.dp.toPx())
                val v=range*i/20f
                val txt=if(v%1f==0f)v.toInt().toString() else v.toString()
                drawContext.canvas.nativeCanvas.drawText((if(i>0)"+" else "")+txt,p.x,p.y+4.dp.toPx(),paint)
            }
        }
        if(value!=null){
            val angle=(value/range).coerceIn(-1.0,1.0).toFloat()*60
            val col=if(abs(value)<3.05)c.green else c.gold
            drawLine(col,point(angle,r+6.dp.toPx()),point(angle,r-20.dp.toPx()),4.dp.toPx(),StrokeCap.Round)
            drawCircle(col,5.dp.toPx(),point(angle,r))
        }
    }
}
