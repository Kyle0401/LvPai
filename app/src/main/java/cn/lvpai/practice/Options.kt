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

@Composable fun Options(page:Page,done:()->Unit){
    val c=Ink.current
    var num by rememberSaveable{mutableStateOf(Studio.rhythm.bpm.toString())}
    var tab by rememberSaveable{mutableIntStateOf(0)}
    val valid=num.toIntOrNull()?.let{it in 20..400}==true
    Dialog(onDismissRequest=done, properties=DialogProperties(usePlatformDefaultWidth=false)){
        Surface(Modifier.padding(horizontal=12.dp,vertical=12.dp).widthIn(max=540.dp).heightIn(max=800.dp)
            .fillMaxWidth().navigationBarsPadding().imePadding(),
            color=c.surface,shape=RoundedCornerShape(24.dp)){
            Column(Modifier.padding(horizontal=18.dp, vertical=12.dp)){
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
                    val title=when(page){
                        Page.TUNE->"律制与调性"
                        Page.BPM->"起始速度"
                        Page.RHYTHM->"节拍与训练"
                        else->"律拍使用指南"
                    }
                    Txt(title,20,c.ink,Bold,Modifier.weight(1f))
                    TextButton(onClick=done){Txt(if(page==Page.BPM)"取消" else "完成",16,c.green,Bold)}
                }
                if(page==Page.RHYTHM){
                    Choices(listOf("拍号","节奏","训练"),tab,3){tab=it}
                    Spacer(Modifier.height(5.dp))
                }
                HorizontalDivider(color=c.line)
                key(tab){
                    Column(Modifier.weight(1f,page==Page.RHYTHM).verticalScroll(rememberScrollState()).padding(vertical=8.dp),
                        verticalArrangement=Arrangement.spacedBy(9.dp)){
                        when(page){
                            Page.TUNE -> TuneOptions()
                            Page.BPM -> {
                                OutlinedTextField(num,{input->num=input.filter{it.isDigit()}.take(3)},Modifier.fillMaxWidth(),
                                    singleLine=true,keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),
                                    isError=!valid,label={Text("20～400 BPM")})
                                Button(onClick={Studio.change(Studio.rhythm.copy(bpm=num.toInt()));done()},
                                    Modifier.fillMaxWidth(),enabled=valid){Text("设置速度")}
                            }
                            Page.RHYTHM -> when(tab){0->MeterOptions();1->PulseOptions();else->TrainingOptions()}
                            else -> Guide()
                        }
                    }
                }
            }
        }
    }
}
@Composable fun Heading(s:String)=Txt(s,15,Ink.current.ink,Bold,Modifier.padding(top=5.dp),lines=2)
@Composable fun Hint(s:String)=Txt(s,13,Ink.current.sub,lines=8)

@Composable fun Choices(labels:List<String>,choice:Int,cols:Int=3,change:(Int)->Unit){
    val c=Ink.current
    Column(verticalArrangement=Arrangement.spacedBy(6.dp)){
        for(row in labels.indices step cols){
            Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)){
                for(j in 0 until cols){
                    val i=row+j
                    if(i<labels.size){
                        val selected=choice==i
                        Box(Modifier.weight(1f).heightIn(min=44.dp).clip(RoundedCornerShape(13.dp))
                            .background(if(selected)c.green else c.paper)
                            .semantics{this.selected=selected}.hit(labels[i]){change(i)}
                            .padding(4.dp),contentAlignment=Alignment.Center){
                            Txt(labels[i],if(cols>=4)13 else 14,if(selected)c.onGreen else c.ink,Semi,lines=2,center=true)
                        }
                    }else Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}
@Composable fun TuneOptions(){
    val t=Studio.tuning
    Heading("律制")
    Choices(Temper.entries.map{it.label},t.temper.ordinal){Studio.select(t.copy(temper=Temper.entries[it]))}
    if(t.temper!=Temper.EQUAL){
        if(t.temper==Temper.JUST){
            Heading("调式")
            Choices(listOf("大调","自然小调"),if(t.minor)1 else 0,2){Studio.select(t.copy(minor=it==1))}
        }
        Heading("主音")
        Choices(Tuning.keys,Tuning.keys.indexOf(t.key),6){Studio.select(t.copy(key=Tuning.keys[it]))}
    }
    Heading("基准音  A4 = 442 Hz")
    Hint(when(t.temper){
        Temper.EQUAL -> "每个八度均分为十二个半音，适合与固定音高乐器合奏。"
        Temper.FIFTH -> "从主音沿纯五度推算，调弦时可选 A，依次核对 D、G 和 E。"
        Temper.JUST -> "以所选调性的主要三和弦确定音阶。换调会改变部分单音目标，基准 A 保持不变。"
    })
    HorizontalDivider(color=Ink.current.line)
    Hint("两个音各自按当前律制判断，音程始终按纯律判断。即使两个音都准确，音程也可能偏宽或偏窄。")
}

@Composable fun Step(label:String,n:Int,range:IntRange,change:(Int)->Unit){
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
        Txt(label,14,mod=Modifier.weight(1f),lines=2)
        ButtonPill("",{change(max(range.first,n-1))},Modifier.width(44.dp),2,"minus",access=label+"减少")
        Txt(n.toString(),17,Ink.current.ink,Bold,Modifier.width(48.dp),center=true)
        ButtonPill("",{change(min(range.last,n+1))},Modifier.width(44.dp),2,"plus",access=label+"增加")
    }
}

@Composable fun MeterOptions(){
    val r=Studio.rhythm
    val presets=listOf(2 to 4,3 to 4,4 to 4,3 to 8,5 to 8,6 to 8,7 to 8,9 to 8,12 to 8,2 to 2,5 to 4,7 to 4)
    Heading("常用拍号")
    Choices(presets.map{"${it.first}/${it.second}"},presets.indexOf(r.count to r.den),4){
        val (n,d)=presets[it];Studio.change(r.meter(n,d))
    }
    Heading("自定义拍号  ·  "+r.meter)
    Step("每小节音符数",r.count,1..32){if(it!=r.count)Studio.change(r.meter(it,r.den))}
    val ds=listOf(1,2,4,8,16,32)
    Hint("拍号分母")
    Choices(ds.map{it.toString()},ds.indexOf(r.den),6){Studio.change(r.meter(r.count,ds[it]))}
    Heading("重音分组")
    var grouping by rememberSaveable(r.count,r.groups.joinToString("+")){mutableStateOf(r.groups.joinToString("+"))}
    val parts=Rhythm.parseGrouping(grouping,r.count)
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)){
        OutlinedTextField(grouping,{s->grouping=s.filter{it.isDigit() || it=='+' || it=='＋'}.take(64)},
            Modifier.weight(1f),isError=parts==null,singleLine=true,label={Text("合计 ${r.count} 拍")})
        Button(onClick={parts?.let{Studio.change(r.regroup(it))}},enabled=parts!=null){Text("应用")}
    }
    val suggested=when(r.count){
        5->listOf("2+3","3+2")
        7->listOf("2+2+3","2+3+2","3+2+2")
        6->listOf("3+3","2+2+2")
        4->listOf("2+2","4")
        else->emptyList()
    }
    if(suggested.isNotEmpty())Choices(suggested,suggested.indexOf(r.groups.joinToString("+")),suggested.size){
        grouping=suggested[it]
        Studio.change(r.regroup(Rhythm.parseGrouping(grouping,r.count)!!))
    }
    Hint("用 + 分隔每组的拍数。应用分组会重设重音，具体强弱可在「节奏」中调整。")
}

@Composable fun PulseOptions(){
    val r=Studio.rhythm
    val c=Ink.current
    Heading("计速单位  ·  ${r.bpm} BPM")
    val units=if(r.den==1)listOf(1) else listOf(1,2,3)
    Choices(units.map{Rhythm.unitLabel(r.den,it)},units.indexOf(r.unit),if(units.size>1)3 else 1){
        Studio.change(r.copy(unit=units[it]))
    }
    Hint("一次点击测速代表一个计速单位。当前每小节约 ${fmt(r.count*60.0/r.bpm/r.unit,2)} 秒。")
    Heading("逐拍重音  ·  ${r.groups.joinToString("+")}")
    val labels=listOf("静","弱","次强","强")
    for(start in 0 until r.count step 4){
        Row(horizontalArrangement=Arrangement.spacedBy(6.dp)){
            repeat(4){j->
                val i=start+j
                if(i<r.count){
                    val a=r.accents[i]
                    Box(Modifier.weight(1f).heightIn(min=48.dp).clip(RoundedCornerShape(11.dp))
                        .background(if(a==3)c.green else if(a==2)c.tint else c.paper).hit("编辑第${i+1}拍重音"){flipAccent(r,i)},
                        contentAlignment=Alignment.Center){
                        Txt("${i+1} "+labels[a],13,when(a){3->c.onGreen;2->c.green;else->c.sub},Semi,lines=2)
                    }
                }else Spacer(Modifier.weight(1f))
            }
        }
    }
    Hint("点击按「强 → 次强 → 弱 → 静音」循环。静音拍保留原时长。")
    Heading("节奏细分")
    Choices(Split.entries.map{it.label},r.split.ordinal,3){Studio.change(r.copy(split=Split.entries[it]))}
    Hint(if(r.split==Split.GROUP)"按分组发声，只响每组第一拍，其他位置继续计时。"
        else "按拍号分母细分。以 4/4 为例，二等分为八分音符，四等分为十六分音符。")
    Heading("音色")
    Choices(Timbre.entries.map{it.title},r.voice.ordinal){Studio.change(r.copy(voice=Timbre.entries[it]))}
    Heading(if(r.volume==0)"音量  ·  仅视觉提示" else "音量  ·  ${r.volume}%")
    Slider(r.volume.toFloat(),{Studio.change(r.copy(volume=it.roundToInt()))},
        modifier=Modifier.semantics{contentDescription="节拍音量"},valueRange=0f..100f)
}

@Composable fun Toggle(label:String,on:Boolean,action:(Boolean)->Unit){
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically){
        Txt(label,16,Ink.current.ink,Bold,Modifier.weight(1f),lines=2)
        Switch(checked=on,onCheckedChange=action,modifier=Modifier.semantics{contentDescription=label})
    }
}
@Composable fun TrainingOptions(){
    val r=Studio.rhythm
    Toggle("渐进提速",r.ramp){Studio.change(r.copy(ramp=it,target=max(r.bpm,r.target)))}
    if(r.ramp){
        Step("每隔几小节",r.every,1..99){Studio.change(r.copy(every=it))}
        Step("增加 BPM",r.inc,1..40){Studio.change(r.copy(inc=it))}
        Step("目标 BPM",maxOf(r.bpm,r.target),r.bpm..400){Studio.change(r.copy(target=it))}
        Slider(maxOf(r.bpm,r.target).toFloat(),{Studio.change(r.copy(target=maxOf(r.bpm,it.roundToInt())))},
            Modifier.semantics{contentDescription="目标速度"},valueRange=20f..400f)
        Hint("从 ${r.bpm} BPM 开始，每 ${r.every} 小节加 ${r.inc} BPM，到 ${max(r.target,r.bpm)} BPM 后保持。")
    }else Hint("按固定小节数提高速度，逐步练到目标速度。")
    HorizontalDivider(color=Ink.current.line)
    Toggle("静音训练",r.gaps){Studio.change(r.copy(gaps=it))}
    if(r.gaps){
        Step("发声小节数",r.onBars,1..99){Studio.change(r.copy(onBars=it))}
        Step("静音小节数",r.offBars,1..99){Studio.change(r.copy(offBars=it))}
        Toggle("静音时隐藏拍点",r.hide){Studio.change(r.copy(hide=it))}
        Hint("循环播放 ${r.onBars} 小节并静音 ${r.offBars} 小节。静音期间计时和渐进提速继续。")
    }else Hint("节拍器按整小节静音，恢复时检验自己的节奏。")
    HorizontalDivider(color=Ink.current.line)
    Hint("暂停会保留训练进度。按方形停止键可回到第一小节和起始速度。")
}

@Composable private fun Guide(){
    Txt(CREDIT,15,Ink.current.green,Semi)
    Heading("开始调音")
    Hint("默认使用「单音」。点「开启调音」并允许麦克风，持续演奏一个音。小字为实测频率，指针向左为偏低，向右为偏高。基准音固定 A4 = 442 Hz。点左上角的律制名称换调。")
    Heading("练双音")
    Hint("点调音面板下方的「双音」，可在调音过程中随时切换。「双刻度」按当前律制显示两个音，「音程表盘」按纯律判断音程。读数不稳时请减少揉弦，先拉一个音再加入第二个音。")
    Hint("纯八度的泛音容易重合，有时只能测到一个音。三全音列出增四度和减五度两种参照。")
    Heading("节拍与训练")
    Hint("点速度数字直接输入，连续点「测速」估算速度。拍格下的点数表示重音强度。进入设置可编辑分组、音色和细分，或组合提速和静音训练。")
    Heading("同时使用")
    Hint("外放可能干扰识别，可降低节拍音量、使用耳机，或将音量调至零仅看拍点。应用不可见时释放麦克风，节拍器可通过通知栏控制。")
    Heading("隐私")
    Hint("声音仅在本机实时分析，不存储、不上传。无需联网。")
    Txt("律拍  1.1.0",12,Ink.current.sub)
}
