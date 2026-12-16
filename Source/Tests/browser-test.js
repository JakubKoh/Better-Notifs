const vm=require("vm"),fs=require("fs"),assert=require("assert");
const script=fs.readFileSync("Browser Extension/watch.js","utf8");
let now=1000,stop=true,timer,events=[],video={paused:false,readyState:4};
let ctx={window:{addEventListener(){}},Date:{now:()=>now},URL,chrome:{runtime:{id:"test",sendMessage:async m=>events.push(m)}},location:{hostname:"claude.ai",pathname:"/chat/a"},MutationObserver:class{observe(){}},setInterval:(f,t)=>{if(t!==10000)timer=f},navigator:{},document:{visibilityState:"visible",hasFocus:()=>true,querySelector:s=>s==="video"?video:s.includes("stop response")&&stop,querySelectorAll:()=>[{textContent:"done"}],addEventListener(){},title:"A clip - YouTube"}}
vm.runInNewContext(script,ctx);timer();stop=false;timer();now+=1000;timer();timer();assert.deepStrictEqual(events.map(x=>x.kind),["connected","working","finished"])
ctx.location={hostname:"www.youtube.com",href:"https://www.youtube.com/watch?v=abcdefghijk"}
let action,disconnected=false
ctx.crypto=require("crypto")
ctx.chrome.runtime.connect=({name})=>{
 assert.match(name,/^controls-[0-9a-f]{16}$/)
 return {disconnect(){disconnected=true},onDisconnect:{addListener(){}},onMessage:{addListener(fn){action=fn}}}
}
Object.assign(video,{currentTime:42,duration:100,playbackRate:1.5,pause(){this.paused=true},play(){this.paused=false;return Promise.resolve()}})
vm.runInNewContext(script,{...ctx})
assert.equal(events[5].art,"https://i.ytimg.com/vi/abcdefghijk/mqdefault.jpg")
assert.equal(events[5].youtubeFocus,"yes")
assert.equal(events[5].position,"42")
assert.equal(events[5].duration,"100")
assert.equal(events[5].rate,"1.5")
action(1);assert.equal(events.at(-1).paused,"yes")
action(0);assert.equal(video.currentTime,37)
action(2);assert.equal(video.currentTime,42)
video.currentTime=2;action(0);assert.equal(video.currentTime,0)
video.currentTime=98;action(2);assert.equal(video.currentTime,100)
action(1);assert.equal(events.at(-1).paused,"no")
video.paused=true;timer();assert.equal(events.at(-1).kind,"paused");assert(disconnected)
console.log("PASS Claude events, video progress, pause/resume, five-second jumps and boundaries")
let onConnect,receive,forwarded
const listener={addListener(){}}
const native={onMessage:{addListener(cb){receive=cb}},onDisconnect:listener,postMessage(name){assert.equal(name,"controls-0123456789abcdef")}}
vm.runInNewContext(fs.readFileSync("Browser Extension/worker.js","utf8"),{chrome:{runtime:{
 onMessage:listener,onStartup:listener,onInstalled:listener,onConnect:{addListener(cb){onConnect=cb}},
 connectNative(name){assert.equal(name,"local.betternotifs.bridge");return native}
}}})
const port={name:"controls-0123456789abcdef",sender:{tab:{id:123},url:"https://www.youtube.com/watch?v=abcdefghijk"},onDisconnect:listener,postMessage(cmd){forwarded=cmd}}
onConnect(port)
receive(2)
assert.equal(forwarded,2)
let refused=false
onConnect({...port,sender:{tab:{id:123},url:"https://claude.ai/"},disconnect(){refused=true}})
assert(refused)
console.log("PASS tab-specific worker routing and origin check")
