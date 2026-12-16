chrome.runtime.onMessage.addListener((message, sender) => {
 if(sender.tab) chrome.runtime.sendNativeMessage("local.betternotifs.bridge",{...message,id:String(sender.tab.id)}).catch(e=>console.warn(e.message))
})

function verifyConnection() {
  chrome.runtime.sendNativeMessage("local.betternotifs.bridge",{kind:"connected"}).catch(e=>console.warn(e.message))
}
chrome.runtime.onInstalled.addListener(verifyConnection)
chrome.runtime.onStartup.addListener(verifyConnection)
