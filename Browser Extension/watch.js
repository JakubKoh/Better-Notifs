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
 function report(){
  const v=document.querySelector("video")
  if(v&&!v.paused&&!v.ended&&v.readyState>=2){
   playing=true
   const id=new URL(location.href).searchParams.get("v")||location.pathname.match(/^\/shorts\/([\w-]+)/)?.[1]
   const art=id&&/^[\w-]{11}$/.test(id)?"https://i.ytimg.com/vi/"+id+"/mqdefault.jpg":navigator.mediaSession?.metadata?.artwork?.[0]?.src||""
   send({kind:"youtube",youtubeFocus:focusState()==="yes"?"yes":"background",art,title:(navigator.mediaSession?.metadata?.title||document.title.replace(/ - YouTube( Music)?$/,"")).slice(0,200),artist:(navigator.mediaSession?.metadata?.artist||"").slice(0,120)})
  }else if(playing){playing=false;send({kind:"paused"})}
 }
 for(const event of ["playing","pause","ended"])document.addEventListener(event,report,true)
 setInterval(report,2500);report()
}
