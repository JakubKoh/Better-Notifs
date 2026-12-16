const send = data => { if(chrome.runtime?.id) chrome.runtime.sendMessage(data).catch(()=>{}) }
send({kind:"connected"})
if(location.hostname==="claude.ai"){
 let busy=false, idle=0, question=false, path=location.pathname
 function check(){
  if(path!==location.pathname){if(busy)send({kind:"idle"});busy=false;idle=0;question=false;path=location.pathname}
  const stop=document.querySelector('button[aria-label*="stop response" i],button[aria-label*="stop generating" i],[data-testid="stop-button"],button[aria-label="Stop" i]')
  const ask=!!document.querySelector('[data-testid*="ask-user" i], [data-testid*="ask_user" i], [role="dialog"] button[aria-label*="allow" i]')
  if(ask&&!question)send({kind:"question"})
  question=ask
  if(stop){if(!busy)send({kind:"working"});busy=true;idle=0}
  else if(busy && !ask){
   if(!idle)idle=Date.now()
   if(Date.now()-idle>=850){
    busy=false
    const turns=document.querySelectorAll('[data-is-streaming],.font-claude-response')
    send({kind:turns[turns.length-1]?.textContent.trim().endsWith("?")?"question":"finished"})
   }
  }
 }
 setInterval(check,350);setInterval(()=>{if(busy)send({kind:"working"})},10000)
 window.addEventListener("pagehide",()=>{if(busy)send({kind:"idle"})})
 new MutationObserver(check).observe(document.body,{childList:true,subtree:true})
}else{
 let playing=false
 function focusState(){return document.visibilityState==="visible" && document.hasFocus() ? "yes":"no"}
 function announce(){send({kind:"view",youtubeFocus:focusState()})}
 window.addEventListener("focus",announce)
 window.addEventListener("blur",announce)
 document.addEventListener("visibilitychange",announce)
 window.addEventListener("pagehide",()=>send({kind:"paused",youtubeFocus:"no"}))
 announce()
 setInterval(()=>{if(focusState()==="yes")announce()},4000)
 let port,channel="",controlled,held=false,videoKey=""
 function disconnect(){
  const old=port
  port=null;channel="";held=false
  old?.disconnect()
 }
 function connect(v,key){
  if(port && controlled===v && key===videoKey)return
  disconnect()
  controlled=v;videoKey=key
  if(!chrome.runtime?.id)return
  channel=crypto.randomUUID().replaceAll("-","").slice(0,16)
  const current=port=chrome.runtime.connect({name:"controls-"+channel})
  current.onDisconnect.addListener(()=>{if(port===current){port=null;channel=""}})
  current.onMessage.addListener(action=>{
   if(port!==current || v!==document.querySelector("video") || key!==videoID() || v.ended)return
   if(action===1){
    if(v.paused)v.play().catch(report)
    else {held=true;v.pause()}
   }else if((action===0||action===2) && Number.isFinite(v.duration)){
    v.currentTime=Math.max(0,Math.min(v.duration,v.currentTime+(action===0?-5:5)))
   }
   report()
  })
 }
 function videoID(){return new URL(location.href).searchParams.get("v")||location.pathname.match(/^\/shorts\/([\w-]+)/)?.[1]||""}
 window.addEventListener("pagehide",disconnect)
 function report(){
  const v=document.querySelector("video"),id=videoID()
  if(v && !v.ended && ((!v.paused && v.readyState>=2) || (held && controlled===v && videoKey===id))){
   if(!v.paused)held=false
   connect(v,id)
   playing=true
   const art=id&&/^[\w-]{11}$/.test(id)?"https://i.ytimg.com/vi/"+id+"/mqdefault.jpg":navigator.mediaSession?.metadata?.artwork?.[0]?.src||""
   send({kind:"youtube",channel,position:String(v.currentTime||0),duration:String(Number.isFinite(v.duration)?v.duration:0),rate:String(v.playbackRate||1),paused:v.paused?"yes":"no",youtubeFocus:focusState()==="yes"?"yes":"background",art,title:(navigator.mediaSession?.metadata?.title||document.title.replace(/ - YouTube( Music)?$/,"")).slice(0,200),artist:(navigator.mediaSession?.metadata?.artist||"").slice(0,120)})
  }else if(playing){playing=false;disconnect();send({kind:"paused"})}
 }
 for(const event of ["playing","pause","ended","seeked","ratechange"])document.addEventListener(event,report,true)
 setInterval(report,2500);report()
}
