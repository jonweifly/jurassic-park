"""Build a standalone, offline A/B monitor from two Godot master-bus takes."""
import base64
import json
from pathlib import Path
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[1] / "godot/captures/soundscape"
takes = []
rms = []
for name in ("before", "after"):
    path = OUT / (name + ".wav")
    with wave.open(str(path)) as src:
        rate = src.getframerate()
        assert src.getnframes() == 26*rate and src.getnchannels() == src.getsampwidth() == 2
        x = np.frombuffer(src.readframes(26*rate), dtype="<i2").astype(float) / 32768
        assert 0.01 < abs(x).max() < 1
        rms.append(np.sqrt(np.mean(x*x)))
        peaks = [round(float(abs(block).max()), 4) for block in np.array_split(x, 336)]
    takes.append(dict(wav=base64.b64encode(path.read_bytes()).decode(), peaks=peaks))
for take, value in zip(takes, rms):
    take["trim"] = round(float(min(rms) / value), 5)

page = """<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>失落岛屿 · 听见雨林</title>
<style>
*{box-sizing:border-box}body{color:#f2efda;background:radial-gradient(ellipse at top right,#163c35,#081817 68%);min-height:100vh;
font:16px/1.65 system-ui,sans-serif;margin:0;padding:clamp(16px,6vh,72px) 5vw}
main{max-width:920px;margin:auto}header,section,nav,footer,.bar{display:flex;align-items:center;flex-wrap:wrap;gap:12px}
header,.bar,footer{justify-content:space-between}small,time{font:13px ui-monospace,monospace;letter-spacing:.07em;color:#94c9b9}
h1{font-size:clamp(32px,6vw,57px);margin:20px 0 0;letter-spacing:.03em}p{margin:.4em 0 1.6em;color:#b1ccc3}
article{padding:clamp(15px,3vw,30px);border-radius:22px;background:#0c2321e6;border:1px solid #355851}
button{color:#c1dbcd;background:#173732;border:1px solid #45645a;border-radius:10px;font:inherit;cursor:pointer;padding:10px 20px}
button:hover{border-color:#ffda92}button[aria-pressed=true]{background:#99dbc2;color:#092721;border-color:#99dbc2;font-weight:650}
#a[aria-pressed=true],#play{background:#f4c774;color:#291f10;border-color:#f4c774}#play{min-width:96px;font-weight:650}
#wave{position:relative;margin:24px 0 10px}canvas,#seek{width:100%;height:114px;display:block}
#seek{position:absolute;inset:0;margin:0;opacity:0;cursor:pointer}#wave:focus-within{outline:2px solid #f2d690}
.bar{margin:20px 0 6px}#scenes{display:grid;grid-template-columns:repeat(4,1fr);margin:18px 0}
#scenes button{display:grid;text-align:left;padding:14px 16px}#scenes small{font-size:12px;color:inherit;opacity:.76}
footer,label{color:#a5bfb3;font-size:14px}input{accent-color:#f4c774;vertical-align:middle}#note{margin:12px 0 0;min-height:2em}
@media(max-width:650px){#scenes{grid-template-columns:repeat(2,1fr)}button{padding:8px 12px}header small:last-child{display:none}}
</style><main><header><small>LOST ISLE　 /　 野外录音室</small><small>GODOT 4.4　 ·　 STEREO</small></header>
<h1>听见雨林</h1><p>戴上耳机，从较低音量开始。播放时切换 A 和 B，比较同一时刻的声音。</p>
<article><div class="bar" style="margin-top:0"><section><button id="a">A　原版</button><button id="b">B　新版</button></section>
<time id="timer">00.0 / 26.0 s</time></div>
<div id="wave"><canvas id="bars" width="1680" height="228"></canvas><input aria-label="试听位置" type="range" id="seek" min="0" max="26" step=".01" value="0"></div>
<div class="bar"><section><button id="play">播放</button><button id="again">从头听</button></section>
<section><label><input id="loop" type="checkbox"> 循环当前段</label><label><input id="match" type="checkbox"> 匹配整段平均电平</label></section></div></article>
<nav id="scenes"></nav><p id="note"></p>
<footer><span>固定场景 · 游戏主总线录制 · 26 秒</span><span>按 A / B 切换版本，空格播放或暂停</span></footer>
</main><script>
const takes=__TAKES__;
const chapters=[
 [0,'林地与浅水','听草叶、沙土和涉水的变化，留意鞋跟着地和脚尖离地的间隔。'],
 [6.5,'采集与施工','从砍木、卸下木料，到锤击和采矿。'],
 [10,'迅猛龙','从右侧靠近，听爪声和嘶声。随后响起反击的枪声。'],
 [15,'暴君逼近','从左侧进入雨幕。先听重踏，再听吼声如何移向中央，最后是近身喘息。']
];
const $=id=>document.getElementById(id), canvas=$('bars'), pen=canvas.getContext('2d');
let ctx, buffers, tracks=[], gains=[], version=1, pos=0, start=0, busy=false, segment=-1;
const running=()=>tracks.length>0, chapter=t=>chapters.findLastIndex(c=>c[0]<=t);
function show(){
 const t=running()?Math.max(pos,ctx.currentTime-start):pos;
 const end=$('loop').checked?(chapters[chapter(pos)+1]?.[0]??26):26;
 if(running() && t>=end){
   const from=chapters[chapter(pos)][0];halt();
   if($('loop').checked){pos=from;begin()}else pos=0;
   return;
 }
 const ch=chapter(t);
 if(ch!==segment){
  segment=ch;$('note').textContent=chapters[ch][2];
  [...$('scenes').children].forEach((el,i)=>el.setAttribute('aria-pressed',i===ch));
 }
 $('timer').textContent=t.toFixed(1).padStart(4,'0')+' / 26.0 s';$('seek').value=t;
 pen.clearRect(0,0,1680,228);
 takes[version].peaks.forEach((p,i)=>{
  pen.fillStyle=i*5<=t/26*1680?(version?'#9ce3c9':'#f4c774'):'#416e63';
  const h=4+Math.min(106,Math.sqrt(p)*119);pen.fillRect(i*5,114-h,3,2*h);
 });
 pen.fillStyle='#fff4c0';pen.fillRect(t/26*1678,0,3,228);
}
function select(i){
 version=i;['a','b'].forEach((id,n)=>$(id).setAttribute('aria-pressed',i===n));
 gains.forEach((g,n)=>g.gain.setTargetAtTime(level(n),ctx.currentTime,.012));show();
}
function level(n){return version===n ? .76*($('match').checked?takes[n].trim:1) : 0}
function halt(){
 if(!running())return;
 pos=Math.min(26,Math.max(pos,ctx.currentTime-start));
 tracks.forEach((s,i)=>{gains[i].gain.setTargetAtTime(0,ctx.currentTime,.004);s.stop(ctx.currentTime+.025)});
 tracks=[];gains=[];$('play').textContent='播放';
}
function begin(){
 if(pos>=26)pos=0;
 const when=ctx.currentTime+.014;start=when-pos;
 buffers.forEach((b,i)=>{
  const src=ctx.createBufferSource(),gain=ctx.createGain();src.buffer=b;
  src.connect(gain);gain.connect(ctx.destination);gain.gain.value=0;
  gain.gain.setTargetAtTime(level(i),when,.004);src.start(when,pos);tracks.push(src);gains.push(gain)
 });
 $('play').textContent='暂停';
}
async function toggle(){
 if(busy)return;
 if(running()){halt();show();return}
 busy=true;
 try{
  ctx??=new AudioContext();await ctx.resume();
  buffers??=await Promise.all(takes.map(t=>ctx.decodeAudioData(Uint8Array.from(atob(t.wav),c=>c.charCodeAt(0)).buffer)));
  begin()
 }catch(e){$('note').textContent='无法启动音频，请用 Safari 或 Chrome 打开此页面。';console.error(e)}
 finally{busy=false}
}
function seek(t, play=false){
 const resume=running();halt();pos=t;
 if(resume)begin();else if(play)toggle();
 show()
}
chapters.forEach(([t,title],i)=>{
 const b=document.createElement('button');b.innerHTML='<small>0:'+t.toFixed(1).padStart(4,'0')+'</small>'+title;
 b.onclick=()=>seek(t,true);$('scenes').append(b)
});
$('a').onclick=()=>select(0);$('b').onclick=()=>select(1);$('play').onclick=toggle;
$('again').onclick=()=>seek(0,true);$('match').onchange=()=>select(version);
$('loop').onchange=()=>{if(running())seek(Math.max(0,Math.min(25.99,ctx.currentTime-start)))};
$('seek').oninput=e=>seek(Number(e.target.value));
document.addEventListener('keydown',e=>{
 if(e.repeat||e.altKey||e.ctrlKey||e.metaKey)return;
 if(e.code==='Space'){e.preventDefault();toggle()}
 if(e.code==='KeyA')select(0);if(e.code==='KeyB')select(1)
});
function animate(){if(running())show();requestAnimationFrame(animate)}
select(1);animate();
</script></html>"""
(OUT / "compare.html").write_text(page.replace("__TAKES__", json.dumps(takes)), encoding="utf-8")
