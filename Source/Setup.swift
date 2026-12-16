import AppKit
import SwiftUI
import Carbon

struct Browser: Identifiable, Equatable {
    let name: String
    let id: String
    let folder: String
    var page: String {
        switch name {
        case "Edge": return "edge://extensions/"
        case "Brave": return "brave://extensions/"
        default: return "chrome://extensions/"
        }
    }
    var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    static let all = [
        Browser(name:"Chrome", id:"com.google.Chrome", folder:"Google/Chrome"),
        Browser(name:"Arc", id:"company.thebrowser.Browser", folder:"Arc/User Data"),
        Browser(name:"Dia", id:"company.thebrowser.dia", folder:"Dia/User Data"),
        Browser(name:"Brave", id:"com.brave.Browser", folder:"BraveSoftware/Brave-Browser"),
        Browser(name:"Edge", id:"com.microsoft.edgemac", folder:"Microsoft Edge"),
        Browser(name:"Vivaldi", id:"com.vivaldi.Vivaldi", folder:"Vivaldi"),
        Browser(name:"Chromium", id:"org.chromium.Chromium", folder:"Chromium"),
        Browser(name:"Chrome Beta", id:"com.google.Chrome.beta", folder:"Google/Chrome Beta"),
        Browser(name:"Chrome Canary", id:"com.google.Chrome.canary", folder:"Google/Chrome Canary")
    ]
    static func installed() -> [Browser] {
        let preferred=NSWorkspace.shared.urlForApplication(toOpen:URL(string:"https://www.youtube.com")!)
        return all.filter{$0.url != nil}.sorted{ a,b in
            if a.url==preferred {return b.url != preferred}
            if b.url==preferred {return false}
            return a.name < b.name
        }
    }
}
let extensionDir=support.appendingPathComponent("Browser Extension",isDirectory:true)
func saveChanged(_ data:Data,to url:URL)throws {
    if (try? Data(contentsOf:url)) != data {try data.write(to:url,options:.atomic)}
}
func stageExtension()throws{
    try fm.createDirectory(at:extensionDir,withIntermediateDirectories:true)
    for name in ["manifest.json","watch.js","worker.js"]{
        let file=Bundle.main.resourceURL!.appendingPathComponent("Browser Extension/"+name)
        try saveChanged(Data(contentsOf:file),to:extensionDir.appendingPathComponent(name))
    }
}
func register(_ browser:Browser,at root:URL)throws {
    let folder=root.appendingPathComponent(browser.folder).appendingPathComponent("NativeMessagingHosts")
    try fm.createDirectory(at:folder,withIntermediateDirectories:true)
    let manifest:Dict=["name":"local.betternotifs.bridge","description":"Better Notifs event receiver","path":bridge.path,"type":"stdio","allowed_origins":["chrome-extension://"+extensionID+"/"]]
    try saveChanged(json(manifest),to:folder.appendingPathComponent("local.betternotifs.bridge.json"))
}
func hooksPresent(_ url:URL)->Bool {
    guard let data=try? Data(contentsOf:url),let root=try? JSONSerialization.jsonObject(with:data) as? Dict,
          root["disableAllHooks"] as? Bool != true,let hooks=root["hooks"] as? Dict else{return false}
    return hookSpecs.allSatisfy{ name,matcher,event in
        let groups=hooks[name] as? [Dict] ?? []
        return groups.contains{g in
            (g["matcher"] as? String ?? "")==matcher && (g["hooks"] as? [Dict] ?? []).contains{ $0["command"] as? String == hookCommand(event) }
        }
    }
}
func codeInstalled()->Bool{
    let paths=[".local/bin/claude",".claude/local/claude",".bun/bin/claude"].map{home.appendingPathComponent($0).path}
    return (paths+["/opt/homebrew/bin/claude","/usr/local/bin/claude"]).contains{fm.isExecutableFile(atPath:$0)}
        || fm.fileExists(atPath:settings.path)
        || fm.fileExists(atPath:settings.deletingLastPathComponent().appendingPathComponent("projects").path)
}
let spotifyID="com.spotify.client"
func permissionForSpotify(_ prompt:Bool)->OSStatus{
    let target=NSAppleEventDescriptor(bundleIdentifier:spotifyID)
    return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, prompt)
}
extension Model {
    func configureCode(_ enabled:Bool){
        do {
            if enabled {try installBridge()}
            try config(settings,enabled:enabled)
            connected=hooksPresent(settings)
            defaults.set(!enabled,forKey:"skipClaudeSetup")
            notice=enabled ? "Claude Code is ready. Restart any sessions that were already open.":"Claude Code disconnected. It will stay disconnected."
        }catch{notice="Claude Code setup failed. "+error.localizedDescription}
    }
    func prepare(){
        guard !isTest else{return}
        browsers=Browser.installed()
        hasSpotify=NSWorkspace.shared.urlForApplication(withBundleIdentifier:spotifyID) != nil
        hasDesktop=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.anthropic.claudefordesktop") != nil
        hasCode=codeInstalled()
        connected=hooksPresent(settings)
        do {
            try installBridge()
            if hasCode && !connected && !defaults.bool(forKey:"skipClaudeSetup"){configureCode(true)}
            try stageExtension()
        }catch{notice="Couldn’t prepare Better Notifs. "+error.localizedDescription;return}
        for b in browsers {
            do{try register(b,at:home.appendingPathComponent("Library/Application Support"))}
            catch{notice="Couldn’t prepare "+b.name+". "+error.localizedDescription}
        }
        checkSpotify(false)
    }
    func checkSpotify(_ prompt:Bool){
        guard !isTest,hasSpotify,!spotifyChecking else{return}
        if NSRunningApplication.runningApplications(withBundleIdentifier:spotifyID).isEmpty {
            spotifyAllowed=false;spotifyDenied=false;spotifyStatus="Open Spotify to connect"
            if prompt,let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:spotifyID){
                NSWorkspace.shared.openApplication(at:url,configuration:.init()){_,error in
                    DispatchQueue.main.asyncAfter(deadline:.now()+1){
                        if let error{self.notice=error.localizedDescription}
                        else if !NSRunningApplication.runningApplications(withBundleIdentifier:spotifyID).isEmpty{self.checkSpotify(true)}
                    }
                }
            }
            return
        }
        spotifyChecking=true
        DispatchQueue.global(qos:.userInitiated).async{
            let result=permissionForSpotify(prompt)
            DispatchQueue.main.async {
                self.spotifyChecking=false
                self.spotifyAllowed=result==noErr
                self.spotifyDenied=result == -1743
                if self.spotifyAllowed {
                    self.spotifyStatus="Connected"
                    if self.mode==0{self.spotifyStatus="Connected · Now Playing is off"}
                    if self.mode != 0 {self.spotifyInitial()}
                } else {
                    self.spotifyStatus=self.spotifyDenied ? "Allow Spotify under Automation":"Allow access for track titles and artwork"
                    if prompt && self.spotifyDenied{self.openAutomation()}
                }
            }
        }
    }
    func openAutomation(){
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }
    func browserWizard(){
        prepare()
        if let panel=guide {panel.makeKeyAndOrderFront(nil);return}
        let panel=NSPanel(contentRect:.zero,styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
        panel.title="Connect your browsers"
        panel.isFloatingPanel=true;panel.hidesOnDeactivate=false;panel.isReleasedWhenClosed=false
        panel.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary]
        let view=NSHostingView(rootView:BrowserGuide(model:self))
        panel.contentView=view
        panel.setContentSize(NSSize(width:395,height:CGFloat(380+min(5,browsers.count)*46)))
        if let frame=NSScreen.main?.visibleFrame{panel.setFrameTopLeftPoint(NSPoint(x:frame.maxX-420,y:frame.maxY-48))}
        guide=panel
        panel.makeKeyAndOrderFront(nil)
    }
    func start(_ browser:Browser){
        guard let app=browser.url else{return}
        do{
            try installBridge();try stageExtension()
            try register(browser,at:home.appendingPathComponent("Library/Application Support"))
        }catch{guideNote=error.localizedDescription;return}
        selectedBrowser=browser
        guideNote="If the page didn’t open, copy the address below and paste it into "+browser.name+"."
        // Request a new, empty extensions tab. Never inspect a user's browsing data.
        let script="""
        with timeout of 12 seconds
          tell application id "\(browser.id)"
            activate
            if (count of windows) is 0 then make new window
            tell front window to make new tab with properties {URL:"\(browser.page)"}
          end tell
        end timeout
        """
        NSWorkspace.shared.openApplication(at:app,configuration:.init()){_,err in
            DispatchQueue.main.async{
                guard err==nil else{self.guideNote=err!.localizedDescription;return}
                var error:NSDictionary?
                _=NSAppleScript(source:script)?.executeAndReturnError(&error)
                if error != nil {self.guideNote="Copy the address below and paste it in the "+browser.name+" address bar."}
                self.guide?.orderFrontRegardless()
            }
        }
    }
}
struct BrowserGuide:View{
    @ObservedObject var model:Model
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Claude web & YouTube").font(.title2.bold())
            Text("Set up each browser you use. Allow Better Notifs to open the extensions page if asked.").fixedSize(horizontal:false,vertical:true)
            ScrollView {
                VStack(spacing:4){
                    ForEach(model.browsers){b in
                        HStack{
                            if let url=b.url{Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:26,height:26)}
                            Text(b.name).fontWeight(.medium)
                            Spacer()
                            if model.confirmed.contains(b.id){Image(systemName:"checkmark.circle.fill").foregroundStyle(tangerine).help("Browser connection verified")}
                            Button(model.selectedBrowser==b ? "Open again":"Open"){model.start(b)}
                        }.padding(.horizontal,10).frame(height:40).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
                    }
                }
            }.frame(height:CGFloat(min(5,model.browsers.count)*46))
            if let b=model.selectedBrowser {
                HStack{Text(b.page).font(.system(.caption,design:.monospaced));Spacer();Button("Copy address"){copy(b.page)}}
                Text(model.guideNote).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }else{
                Text("Safari and Firefox don’t support this extension.").font(.caption).foregroundStyle(.secondary)
            }
            Text("1. Turn on Developer mode.\n2. Drag the folder below onto the extensions page.\n3. Refresh your Claude and YouTube tabs.").lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            HStack{
                Label("Drag this folder",systemImage:"folder.fill").fontWeight(.semibold).foregroundStyle(accent).padding(10).background(accent.opacity(0.12),in:RoundedRectangle(cornerRadius:9))
                    .overlay(FolderDragView())
                Spacer()
                Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting([extensionDir])}
            }
            HStack(alignment:.top){
                Text("Can’t drag? Click Load unpacked, press ⇧⌘G, paste the folder path and press Return.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Button("Copy path"){copy(extensionDir.path)}
            }
            Spacer(minLength:0)
        }.padding(18).frame(width:395,alignment:.topLeading)
    }
    func copy(_ text:String){NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string)}
}

// Pass a file URL directly. SwiftUI's file provider can copy the extension into
// a disposable drag cache, leaving Chromium attached to an outdated copy.
struct FolderDragView:NSViewRepresentable {
    func makeNSView(context:Context)->FolderSource {FolderSource()}
    func updateNSView(_ view:FolderSource,context:Context){}
}
final class FolderSource:NSView,NSDraggingSource {
    override func mouseDown(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent){
        let item=NSDraggingItem(pasteboardWriter:extensionDir as NSURL)
        let point=convert(event.locationInWindow,from:nil)
        item.setDraggingFrame(NSRect(x:point.x-16,y:point.y-16,width:32,height:32),contents:NSWorkspace.shared.icon(forFile:extensionDir.path))
        beginDraggingSession(with:[item],event:event,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
}
