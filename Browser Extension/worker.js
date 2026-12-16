chrome.runtime.onMessage.addListener((message, sender) => {
 if(sender.tab) chrome.runtime.sendNativeMessage("local.betternotifs.bridge",{...message,id:String(sender.tab.id)}).catch(e=>console.warn(e.message))
})

function verifyConnection() {
  chrome.runtime.sendNativeMessage("local.betternotifs.bridge",{kind:"connected"}).catch(e=>console.warn(e.message))
}
chrome.runtime.onInstalled.addListener(verifyConnection)
chrome.runtime.onStartup.addListener(verifyConnection)

// A port belongs to one content script, even across multiple browser profiles.
chrome.runtime.onConnect.addListener(port=>{
 if(!/^controls-[a-f0-9]{16}$/.test(port.name) || !port.sender?.tab ||
    !/^https:\/\/(www|music)\.youtube\.com\//.test(port.sender.url))return port.disconnect()
 const native=chrome.runtime.connectNative("local.betternotifs.bridge")
 native.onMessage.addListener(action=>port.postMessage(action))
 native.onDisconnect.addListener(()=>{void chrome.runtime.lastError;port.disconnect()})
 port.onDisconnect.addListener(()=>native.disconnect())
 native.postMessage(port.name)
})
