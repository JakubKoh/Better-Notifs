const vm=require("vm"),fs=require("fs"),assert=require("assert");
const script=fs.readFileSync("Browser Extension/watch.js","utf8");
let now=1000,stop=true,timer,events=[],video={paused:false,readyState:4};
let ctx={window:{addEventListener(){}},Date:{now:()=>now},URL,chrome:{runtime:{id:"test",sendMessage:async m=>events.push(m)}},location:{hostname:"claude.ai",pathname:"/chat/a"},MutationObserver:class{observe(){}},setInterval:(f,t)=>{if(t!==10000)timer=f},navigator:{},document:{querySelector:s=>s==="video"?video:s.includes("stop response")&&stop,querySelectorAll:()=>[{textContent:"done"}],addEventListener(){},title:"A clip - YouTube"}}
vm.runInNewContext(script,ctx);timer();stop=false;timer();now+=1000;timer();timer();assert.deepStrictEqual(events.map(x=>x.kind),["connected","working","finished"])
ctx.location={hostname:"www.youtube.com",href:"https://www.youtube.com/watch?v=abcdefghijk"};vm.runInNewContext(script,{...ctx});video.paused=true;timer();assert.equal(events[4].art,"https://i.ytimg.com/vi/abcdefghijk/mqdefault.jpg");assert.equal(events[5].kind,"paused");console.log("PASS browser fixtures",events)
