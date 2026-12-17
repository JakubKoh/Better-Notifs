import AppKit
import SwiftUI
import UniformTypeIdentifiers
@_silgen_name("drop_step") func step(_ now:Double,_ event:Int32,_ duration:Double,_ media:Int32)->Int32
let fm=FileManager.default, home=fm.homeDirectoryForCurrentUser
let support=ProcessInfo.processInfo.environment["BN_TEST_ROOT"].map{URL(fileURLWithPath:$0)} ?? home.appendingPathComponent("Library/Application Support/Better Notifs")
let inbox=support.appendingPathComponent("Inbox")
let settings=home.appendingPathComponent(".claude/settings.json")
let bridge=support.appendingPathComponent("bn-bridge")
let defaults=UserDefaults.standard
let accent=Color(red:0.87,green:0.34,blue:0.16)
let tangerine=Color(red:1,green:0.59,blue:0.24)
let sounds=["Glass","Tink","Ping","Pop","Purr","Submarine","Bottle","Blow","Frog","Funk","Hero","Morse","Sosumi","Basso"]
typealias Dict=[String:Any]
func json(_ obj:Any)throws->Data {try JSONSerialization.data(withJSONObject:obj,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])}
let hookSpecs=[("UserPromptSubmit","","working"),("Stop","","finished"),("StopFailure","","failed"),("Interrupt","","idle"),("PreToolUse","AskUserQuestion","question"),("Notification","permission_prompt|elicitation_dialog|agent_needs_input","permission")]
func hookCommand(_ event:String)->String{"\"$HOME/Library/Application Support/Better Notifs/bn-bridge\" "+event}
func config(_ url:URL,enabled:Bool)throws {
 let original=fm.fileExists(atPath:url.path) ? try Data(contentsOf:url):nil
 guard var root=try JSONSerialization.jsonObject(with:original ?? Data("{}".utf8)) as? Dict,
 var hooks=(root["hooks"] ?? Dict()) as? Dict else {throw CocoaError(.fileReadCorruptFile)}
 if enabled && root["disableAllHooks"] as? Bool == true {throw NSError(domain:"Better Notifs",code:1,userInfo:[NSLocalizedDescriptionKey:"Claude has disabled all hooks."])}
 for (name,match,event) in hookSpecs{
  guard var list=(hooks[name] ?? [Dict]()) as? [Dict] else{throw CocoaError(.fileReadCorruptFile)}
  let command=hookCommand(event)
  list.removeAll{ group in
   let items=group["hooks"] as? [Dict]
   return items?.count==1 && items?.first?["command"] as? String == command
  }
  if enabled {
   var group:Dict=["hooks":[["type":"command","command":command,"timeout":5] as Dict]]
   if !match.isEmpty {group["matcher"]=match}
   list.append(group)
  }
  hooks[name]=list.isEmpty ? nil:list
 }
 root["hooks"]=hooks.isEmpty ? nil:hooks
 if let original,try json(root)==json(JSONSerialization.jsonObject(with:original)){return}
 try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
 if let original {
  let backup=url.deletingLastPathComponent().appendingPathComponent("settings.before-drop-\(UUID().uuidString).bak")
  try original.write(to:backup,options:.withoutOverwriting)
  try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:backup.path)
  guard try Data(contentsOf:url)==original else {throw CocoaError(.fileWriteUnknown)}
 }
 try json(root).write(to:url,options:.atomic)
}
func installBridge()throws{
 try fm.createDirectory(at:inbox,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
 let binary=try Data(contentsOf:Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/bn-bridge"))
 if (try? Data(contentsOf:bridge)) != binary {try binary.write(to:bridge,options:.atomic)}
 try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:bridge.path)
}
let extensionID="jicphoggmiapgmhnehlhiddjllfomecn"
func ax(_ el:AXUIElement,_ key:String)->AnyObject? {
 var value:CFTypeRef?
 AXUIElementCopyAttributeValue(el,key as CFString,&value)
 return value
}
func desktop()->Int32{
 guard AXIsProcessTrusted(),let app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.anthropic.claudefordesktop").first else{return 7}
 let root=AXUIElementCreateApplication(app.processIdentifier)
 AXUIElementSetMessagingTimeout(root,0.2)
 AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
 guard let window=ax(root,"AXMainWindow") else{return 7}
 var stack=[window as! AXUIElement], count=0, composer=false, web=false, question=false, inspected=0
 let deadline=Date().addingTimeInterval(0.45)
 while let el=stack.popLast(), count<1700,Date()<deadline{
  count+=1
  let role=ax(el,"AXRole") as? String ?? ""
  if role=="AXWebArea" {web=true}
  if role=="AXTextArea" || role=="AXTextField"{composer=true}
  if web && role=="AXStaticText" && inspected<20,let text=ax(el,"AXValue") as? String {
   inspected+=1
   if text.count>8 && text.trimmingCharacters(in:.whitespacesAndNewlines).hasSuffix("?"){question=true}
  }
  if role=="AXButton" {
   let labels=["AXDescription","AXTitle","AXHelp"].compactMap{ax(el,$0) as? String}.map{$0.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}
   for label in labels {
    if ["stop","stop response","stop generating","stop streaming","stop generation","stop claude"].contains(label){return 5}
    if ["allow once","allow this action","always allow","allow for this session","approve once"].contains(label){return 4}
    if ["send message","send","reply"].contains(label){composer=true}
   }
  }
  if !["AXStaticText","AXImage","AXButton"].contains(role),let kids=ax(el,"AXChildren") as? [AXUIElement]{stack.append(contentsOf:kids)}
 }
 return web && composer ? (question ? 8:6):0
}
struct Flare:Shape{
 func path(in r:CGRect)->Path{
  let w=r.width,h=r.height,c=min(16,h/2)
  var p=Path();p.move(to:.zero)
  p.addQuadCurve(to:CGPoint(x:10,y:10),control:CGPoint(x:10,y:0))
  p.addLine(to:CGPoint(x:10,y:h-c));p.addQuadCurve(to:CGPoint(x:10+c,y:h),control:CGPoint(x:10,y:h))
  p.addLine(to:CGPoint(x:w-10-c,y:h));p.addQuadCurve(to:CGPoint(x:w-10,y:h-c),control:CGPoint(x:w-10,y:h))
  p.addLine(to:CGPoint(x:w-10,y:10));p.addQuadCurve(to:CGPoint(x:w,y:0),control:CGPoint(x:w-10,y:0));p.closeSubpath();return p
 }
}
struct Display:Equatable{
 var kind:Int32=0,title="",detail="",spotify=false,appleMusic=false,localArt:Data?=nil,art="",browser="",preview=false,mascot="Goose"
 var channel="",paused=false,position=0.0,duration=0.0,rate=1.0,sample=Date.distantPast
 var playerID:String? {appleMusic ? musicID:(spotify ? spotifyID:nil)}
 var isMusic:Bool {playerID != nil}
 static func preferred(_ candidates:[(Display,Date)])->Display {
  candidates.filter{$0.0.kind==1}.max{a,b in
   a.0.paused==b.0.paused ? a.1<b.1:a.0.paused
  }?.0 ?? Display()
 }
 var controllable:Bool {kind==1 && !preview && (isMusic || !channel.isEmpty)}
 var icon:String {switch kind{case 1:return isMusic ? "waveform":"play.fill";case 2:return "checkmark";case 3:return "questionmark";default:return "hand.raised.fill"}}
 var color:Color {kind==1 ? (spotify ? tangerine:.red) : kind==2 ? tangerine:.orange}
}
@_silgen_name("bn_control") func sendControl(_ key:UnsafePointer<CChar>,_ action:UInt8)->Bool

struct Transport:View {
 @ObservedObject var state:Island
 let d:Display
 var body:some View {
  let symbols=[d.isMusic ? "backward.end.fill":"gobackward.5",d.paused ? "play.fill":"pause.fill",d.isMusic ? "forward.end.fill":"goforward.5"]
  let labels=[d.isMusic ? "Previous track":"Back 5 seconds",d.paused ? "Play":"Pause",d.isMusic ? "Next track":"Forward 5 seconds"]
  HStack(spacing:8){
   ForEach(0..<3,id:\.self){i in
    Button{state.command?(d,UInt8(i))}label:{
     Image(systemName:symbols[i]).font(.system(size:i==1 ? 14:15,weight:.semibold))
      .foregroundStyle(.white).frame(width:38,height:27)
      .background(.white.opacity(state.highlighted==i ? 0.19:0),in:Capsule()).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(labels[i])
     .disabled(i != 1 && !d.isMusic && d.duration<=0)
   }
  }
 }
}
struct VideoProgress:View {
 let d:Display
 var body:some View {
  TimelineView(.periodic(from:.now,by:0.5)){time in
   let seconds=d.position+(d.paused ? 0:max(0,time.date.timeIntervalSince(d.sample))*d.rate)
   let progress=min(1,max(0,seconds/max(0.001,d.duration)))
   GeometryReader{geo in
    Capsule().fill(.white.opacity(0.24)).overlay(alignment:.leading){
     Capsule().fill(tangerine).frame(width:geo.size.width*progress)
    }
   }.accessibilityLabel("Video progress").accessibilityValue("\(Int(progress*100)) percent")
  }.frame(height:3)
 }
}
// Let the first click reach playback controls while another app is active.
final class IslandHost:NSHostingView<IslandView> {
 override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
}
final class Island:ObservableObject{
 @Published var open=false; @Published var visible=false; @Published var content=Display()
 @Published var notch:CGFloat=38; @Published var width:CGFloat=205
 @Published var highlighted:Int?
 @Published var hovering=false
 var command:((Display,UInt8)->Void)?
 var controls:Bool {hovering && content.controllable}
 var extra:CGFloat {46+(controls ? 34:0)}
 func track(_ point:NSPoint,_ inside:Bool){
  if hovering != inside {hovering=inside}
  let y=panel.frame.maxY-point.y-notch
  let x=point.x-panel.frame.midX
  let active=controls && visible && open && target.kind==1 && abs(x)<65 && y>=45 && y<72
  // Match the three 38 pt hit targets and leave the 8 pt gaps clear.
  let index=active ? (0..<3).first{abs(x-CGFloat($0-1)*46)<19}:nil
  let highlight=(content.isMusic || content.duration>0 || index==1) ? index:nil
  if highlighted != highlight {highlighted=highlight}
  if panel.ignoresMouseEvents==active {panel.ignoresMouseEvents = !active}
 }
 let meter=Meter()
 var target=Display(), serial=0
 let panel=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
 init(){
  panel.animationBehavior = .none;panel.alphaValue=1;panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false;panel.ignoresMouseEvents=true
  panel.hidesOnDeactivate=false;panel.isFloatingPanel=true;panel.becomesKeyOnlyIfNeeded=true
  panel.level = .screenSaver;panel.collectionBehavior=[.canJoinAllApplications,.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
  panel.contentView=IslandHost(rootView:IslandView(state:self))
  position()
 }
 var screen:NSScreen? {
  let pointer=NSEvent.mouseLocation
  return NSScreen.screens.first{NSMouseInRect(pointer,$0.frame,false)} ?? NSScreen.main ?? NSScreen.screens.first
 }
 func restore(){
  position()
  if open {panel.orderFrontRegardless()}
 }
 func position(){
  guard let s=screen else{return}
  notch=s.safeAreaInsets.top
  if let a=s.auxiliaryTopLeftArea,let b=s.auxiliaryTopRightArea {width=b.minX-a.maxX+20}else{width=220}
  panel.setFrame(NSRect(x:s.frame.midX-250,y:s.frame.maxY-140,width:500,height:140),display:true)
 }
 func show(_ d:Display){
  guard target != d else{return}
  meter.select(d.paused ? Display():d)
  if !d.controllable {panel.ignoresMouseEvents=true;highlighted=nil}
  // A track change updates the existing player without closing the notch.
  if open && target.kind==1 && d.kind==1 {target=d;content=d;return}
  target=d;serial+=1;let ticket=serial
  let reduce=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  let switching=open
  if open {withAnimation(.easeOut(duration:0.14)){visible=false;open=false}}
  DispatchQueue.main.asyncAfter(deadline:.now()+(switching ? 0.21:0)){
   guard self.serial==ticket else{return}
   if d.kind==0 {self.panel.orderOut(nil);return}
   self.content=d;self.panel.orderFrontRegardless()
   DispatchQueue.main.asyncAfter(deadline:.now()+0.03){
    guard self.serial==ticket else{return}
    withAnimation(reduce ? .linear(duration:0.1):.spring(response:0.36,dampingFraction:0.81)){self.open=true}
    withAnimation(.easeIn(duration:0.16).delay(0.07)){self.visible=true}
   }
  }
 }
}
struct IslandView:View{
 @ObservedObject var state:Island
 @State var palette:[Color]=[.white,.gray]
 var body:some View{
  let d=state.content
  let expandedHeight=state.notch+(d.kind==1 || d.kind==5 || d.kind==9 ? state.extra:34)
  let height=state.open ? expandedHeight:max(12,state.notch)
  ZStack(alignment:.top){
   Color(.sRGB,white:0,opacity:1)
   HStack(spacing:7){
    if d.kind==5 || d.kind==9 {Companion(name:d.mascot+(d.kind==9 ? "Failed":"")).frame(width:34,height:34)}else if d.kind==1 {Cover(d:d,palette:$palette)}else{Image(systemName:d.icon).font(.system(size:12,weight:.bold)).foregroundStyle(d.color)}
    VStack(alignment:.leading,spacing:1){
     Text(d.title).font(.system(size:13,weight:.semibold)).foregroundStyle(.white).minimumScaleFactor(d.kind==1 ? 1:0.74)
     if !d.detail.isEmpty{Text(d.detail).font(.system(size:11)).foregroundStyle(.white.opacity(0.66))}
    }.lineLimit(1)
    if d.kind==5 {WorkingDots()}
    if d.kind==1 {Spacer(minLength:0);Waves(meter:state.meter,colors:palette)}
   }.padding(.horizontal,21).frame(width:state.width,height:d.kind==1 || d.kind==5 || d.kind==9 ? 40:28).padding(.top,state.notch).opacity(state.visible ? 1:0)
   if d.kind==1 && !d.isMusic && d.duration>0 {
    VideoProgress(d:d).padding(.horizontal,26).padding(.top,state.notch+38).opacity(state.visible ? 1:0)
   }
   if state.controls {
    Transport(state:state,d:d).padding(.top,state.notch+45).opacity(state.visible ? 1:0)
   }
  }.frame(width:state.width,height:height,alignment:.top).animation(.easeOut(duration:0.15),value:state.controls)
   .clipShape(Flare())
   .frame(width:500,height:140,alignment:.top)
 }
}
final class Model: NSObject,ObservableObject{
 let island=Island()
 @Published var preferClaude=defaults.object(forKey:"preferClaude") as? Bool ?? true {didSet{saveRule("preferClaude",preferClaude)}}
 @Published var hidePlayer=defaults.bool(forKey:"hidePlayerFullScreen"){didSet{saveRule("hidePlayerFullScreen",hidePlayer)}}
 @Published var hideAlerts=defaults.bool(forKey:"hideAlertsFullScreen"){didSet{saveRule("hideAlertsFullScreen",hideAlerts)}}
 @Published var hideSource=defaults.bool(forKey:"hideAtSource"){didSet{saveRule("hideAtSource",hideSource)}}
 var fullScreen=false, suppressedAlert=false
 var youtubeFocus=[String:(String,Date)]()
 var frontID=""
 func saveRule(_ key:String,_ value:Bool){
  if !isTest {defaults.set(value,forKey:key)}
  updateContext();refresh()
 }
 func updateContext(){
  guard let front=NSWorkspace.shared.frontmostApplication,let s=island.screen else{return}
  frontID=front.bundleIdentifier ?? ""
  fullScreen=(hidePlayer || hideAlerts || isTest) && VisibilityRules.fullScreen(on:s,front:front)
 }
 @Published var playingVideo=false
 let verifyVideo=CommandLine.arguments.contains("--verify-youtube")
 var reportedVideo=false
 @Published var activity=defaults.object(forKey:"activity") as? Int ?? 1 {didSet{defaults.set(activity,forKey:"activity");refresh()}}
 @Published var mascot=defaults.string(forKey:"mascot") ?? "Goose" {didSet{defaults.set(mascot,forKey:"mascot");refresh()}}
 var jobs=[String:Date](),codexBusy=false,checking=false,demoJob=false
 let codex=CodexActivity()
 var retrying=Set<String>(),checkingRetry=false
 var started=[String:Date]()
 var retryBannerUntil=Date.distantPast
 var retryPoll=Date()
 var failureTimes=[String:Date]()
 func applyRetry(_ state:ClaudeRetry,key:String){
  if state == .retry {
   if retrying.insert(key).inserted {
    retryBannerUntil=Date().addingTimeInterval(3.8)
    if !isTest && Date().timeIntervalSince(lastSound)>1.5 {play();lastSound=Date()}
   }
  } else {
   retrying.remove(key)
   if state == .failed {started[key]=nil;jobs[key]=nil;failureTimes[key]=Date();refresh(9)}
  }
 }
 func recoverRetries(){
  guard connected,!isTest else{return}
  let active=ClaudeRetry.activeCLI()
  // Monitor existing sessions without displaying stale busy flags.
  for (key,result) in ClaudeRetry.scan(active) where result.0 != .failed {
   started[key]=active[key]
   if result.0 == .retry {
    jobs[key]=active[key]?.addingTimeInterval(1800)
    applyRetry(.retry,key:key)
   }
  }
 }
 func scanRetries(){
  guard !checkingRetry,connected,!isTest,!started.isEmpty else{return}
  checkingRetry=true
  let turns=started
  let since=max(retryPoll.addingTimeInterval(-1),Date().addingTimeInterval(-8))
  retryPoll=Date()
  failureTimes=failureTimes.filter{$0.value>=since}
  DispatchQueue.global(qos:.utility).async{
   let results=ClaudeRetry.scan(turns,since:since)
   DispatchQueue.main.async{
    self.checkingRetry=false
    for (key,(state,failure)) in results {
     if let failure,failure > (self.failureTimes[key] ?? .distantPast) {
      self.failureTimes[key]=failure
      if state != .failed || self.started[key] != turns[key] {self.refresh(9)}
     }
     guard self.started[key]==turns[key] else{continue}
     if state == .retry {self.jobs[key]=turns[key]?.addingTimeInterval(1800)}
     self.applyRetry(state,key:key)
    }
   }
  }
 }
 var isTest:Bool{ProcessInfo.processInfo.environment["BN_TEST_ROOT"] != nil}
 func demoActivity(){
  demoJob=true;refresh()
  DispatchQueue.main.asyncAfter(deadline:.now()+4){self.demoJob=false;self.refresh()}
 }
 let music=AppleMusic()
 @Published var mode=defaults.object(forKey:"media") as? Int ?? 1{didSet{defaults.set(mode,forKey:"media");heartbeat();music.enabled=mode != 0;if mode != 0{spotifyInitial();music.read()}else{videos.removeAll();music.reset()};refresh()}}
 @Published var sound=defaults.string(forKey:"sound") ?? "Glass"{didSet{defaults.set(sound,forKey:"sound")}}
 @Published var connected=false; @Published var access=false; @Published var notice=""; @Published var browsers=[Browser]()
 @Published var hasSpotify=false
 @Published var hasDesktop=false
 @Published var hasCode=false
 @Published var spotifyAllowed=false
 @Published var spotifyDenied=false
 @Published var spotifyChecking=false
 @Published var spotifyStatus="Looking for Spotify…"
 @Published var selectedBrowser:Browser?
 @Published var guideNote=""
 @Published var confirmed=Set<String>()
 var guide:NSPanel?
 var browserDetail:String {
  if browsers.isEmpty{return "Install a supported Chromium browser to connect."}
  if !confirmed.isEmpty{return browsers.filter{confirmed.contains($0.id)}.map{$0.name}.joined(separator:", ")+" connected"}
  return "Found "+browsers.map{$0.name}.joined(separator:", ")
 }
 var audio:NSSound?,player=Display(),videos=[String:(Display,Date)](),hover=false,scanning=false,lastAX:Int32=0
 var testMedia=false,prev:Int32=0,ticks=0,stamp=Date.distantPast
 var custom:String?{defaults.string(forKey:"custom")}
 func play(){
  audio?.stop()
  if sound=="Silent"{return}
  if sound=="Custom",let path=custom {audio=NSSound(contentsOfFile:path,byReference:false)}
  else{audio=NSSound(contentsOfFile:"/System/Library/Sounds/"+sound+".aiff",byReference:false)}
  if audio?.play() != true{notice="Couldn’t play that sound. Choose another audio file."}
 }
 func choose(){
  let p=NSOpenPanel();p.allowedContentTypes=[.audio];p.allowsMultipleSelection=false
  if p.runModal() == .OK,let u=p.url {
   guard NSSound(contentsOf:u,byReference:false) != nil else{notice="Choose a playable WAV, MP3, AIFF or M4A file.";return}
   defaults.set(u.path,forKey:"custom");sound="Custom";play()
  }
 }
 func heartbeat(){
  let marker=support.appendingPathComponent("media-active")
  if isTest{return}
  if mode==0 {if fm.fileExists(atPath:marker.path){try? fm.removeItem(at:marker)};return}
  if !fm.fileExists(atPath:marker.path){try? fm.createDirectory(at:inbox,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700]);fm.createFile(atPath:marker.path,contents:nil)}
  try? fm.setAttributes([.modificationDate:Date()],ofItemAtPath:marker.path)
 }
 func setup(){
  island.command={ [weak self] d,action in self?.control(d,action) }
  island.meter.failure={ [weak self] in self?.notice="Waveform unavailable. Check System Audio Recording permission and restart playback." }
  heartbeat()
  prepare()
  if !isTest {
   music.enabled=mode != 0
   music.changed={ [weak self] in self?.refresh() }
   music.error={ [weak self] text in self?.notice=text }
   music.start()
  }
  recoverRetries()
  access=AXIsProcessTrusted()
  DistributedNotificationCenter.default().addObserver(self,selector:#selector(spotify(_:)),name:NSNotification.Name("com.spotify.client.PlaybackStateChanged"),object:nil,suspensionBehavior:.deliverImmediately)
  Timer.scheduledTimer(withTimeInterval:0.1,repeats:true){[weak self] _ in self?.tick()}
 }
 var pausedSpotify=false
 var spotifyRevision=0
 var clearSpotifyAt:Date?
 func spotifyStopped(){
  // Spotify briefly reports stopped between tracks. Keep the controls usable.
  if player.kind==1 && clearSpotifyAt==nil {clearSpotifyAt=Date().addingTimeInterval(1.0)}
 }
 func spotifyPlaying(_ name:String,_ artist:String,_ art:String="",event:Bool=false){
  clearSpotifyAt=nil
  if event || player.kind==0 || player.paused || player.title != name {stamp=Date()}
  let cover=art.isEmpty && player.title==name && player.detail==artist ? player.art:art
  pausedSpotify=false;player=Display(kind:1,title:name,detail:artist,spotify:true,art:cover)
 }
 func control(_ d:Display,_ action:UInt8){
  guard action<3,d.controllable,d.channel==island.target.channel,d.playerID==island.target.playerID,island.target.kind==1 else{return}
  if d.appleMusic {music.control(action);return}
  if !d.isMusic {
   if !d.channel.withCString({sendControl($0,action)}) {notice="Reload Better Notifs in your browser’s extensions, then refresh YouTube."}
   return
  }
  guard spotifyAllowed else{checkSpotify(true);return}
  guard !NSRunningApplication.runningApplications(withBundleIdentifier:spotifyID).isEmpty else{return}
  let verb=["previous track",d.paused ? "play":"pause","next track"][Int(action)]
  spotifyRevision+=1;clearSpotifyAt=nil
  let old=pausedSpotify
  pausedSpotify=action==1 && !d.paused
  var error:NSDictionary?
  _=NSAppleScript(source:"tell application id \"com.spotify.client\" to "+verb)?.executeAndReturnError(&error)
  if error != nil {pausedSpotify=old;notice="Couldn’t control Spotify. Check Automation access.";return}
  if action==1 {player.paused=pausedSpotify;refresh()}
  DispatchQueue.main.asyncAfter(deadline:.now()+0.35){self.spotifyInitial()}
 }
 func spotifyInitial(){
  guard !isTest,spotifyAllowed,!NSRunningApplication.runningApplications(withBundleIdentifier:"com.spotify.client").isEmpty else{return}
  spotifyRevision+=1
  let revision=spotifyRevision
  DispatchQueue.global().async{
   let script="""
   tell application id "com.spotify.client"
     if player state is playing then return {name of current track, artist of current track, artwork url of current track}
   end tell
   """
   var err:NSDictionary?
   let result=NSAppleScript(source:script)?.executeAndReturnError(&err)
   let name=result?.atIndex(1)?.stringValue,artist=result?.atIndex(2)?.stringValue ?? ""
   let cover=result?.atIndex(3)?.stringValue ?? ""
   DispatchQueue.main.async{
    guard self.spotifyRevision==revision else{return}
    if let name {self.spotifyPlaying(name,artist,cover)}else if err==nil && !self.pausedSpotify {self.spotifyStopped()}
   }
  }
 }
 @objc func spotify(_ n:Notification){
  guard let d=n.userInfo else{return}
  DispatchQueue.main.async{
   self.spotifyRevision+=1
   if d["Player State"] as? String=="Playing",let t=d["Name"] as? String{
    self.spotifyPlaying(t,d["Artist"] as? String ?? "",event:true);if self.mode != 0 {self.spotifyInitial()}
   }else if self.pausedSpotify && d["Player State"] as? String=="Paused" {self.clearSpotifyAt=nil;self.player.paused=true}
   else{self.pausedSpotify=false;self.spotifyStopped()}
  }
 }
 func consume(){
  guard let files=try? fm.contentsOfDirectory(at:inbox,includingPropertiesForKeys:[.contentModificationDateKey]) else{return}
  for f in files.sorted(by:{$0.path<$1.path}) where f.pathExtension=="json" {
   defer{try? fm.removeItem(at:f)}
   guard let date=try? f.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,date.timeIntervalSinceNow > -12,
   let data=try? Data(contentsOf:f),let msg=try? JSONSerialization.jsonObject(with:data) as? [String:String],let kind=msg["kind"] else{continue}
   let pid=Int32(f.deletingPathExtension().lastPathComponent.split(separator:"-").last ?? "") ?? 0
   let browser=pid>0 ? NSRunningApplication(processIdentifier:pid)?.bundleIdentifier ?? "":""
   if let b=browsers.sorted(by:{$0.id.count>$1.id.count}).first(where:{browser.lowercased().hasPrefix($0.id.lowercased())}) {
    if !confirmed.contains(b.id){confirmed.insert(b.id)}
   }
   let id=browser+(msg["id"] ?? "")
   if let focus=msg["youtubeFocus"],!browser.isEmpty {
    if focus=="yes" {youtubeFocus[browser]=(id,date)}
    else if focus=="no" && youtubeFocus[browser]?.0==id {youtubeFocus[browser]=nil}
   }
   let session=UUID(uuidString:msg["session"] ?? "")?.uuidString.lowercased()
   let source=msg["id"]==nil ? "code"+(session ?? ""):id
   if session != nil && msg["id"]==nil {
    if kind=="working" {started[source]=date}
    if ["finished","idle","failed"].contains(kind){started[source]=nil}
    retrying.remove(source)
   }
   if ["finished","idle","question","permission","failed"].contains(kind){jobs[source]=nil}
   switch kind{
   case "working":jobs[source]=Date().addingTimeInterval(msg["id"]==nil ? 1800:35)
   case "failed":failureTimes[source]=Date();refresh(9)
   case "finished":refresh(2)
   case "question":refresh(3)
   case "permission":refresh(4)
   case "youtube":
    var d=Display(kind:1,title:msg["title"] ?? "YouTube",detail:msg["artist"] ?? "",art:msg["art"] ?? "",browser:browser)
    func number(_ key:String)->Double {
     guard let n=Double(msg[key] ?? ""),n.isFinite,n>=0,n<1e10 else{return 0}
     return n
    }
    d.channel=msg["channel"] ?? "";d.paused=msg["paused"]=="yes"
    d.position=number("position");d.duration=number("duration");d.rate=number("rate");d.sample=date
    videos[id]=(d,date)
   case "paused":videos[id]=nil
   default:break
   }
  }
 }
 func tick(){
  ticks+=1
  if let s=island.screen{
   if island.panel.frame.midX != s.frame.midX || island.panel.frame.maxY != s.frame.maxY {island.restore()}
   let p=NSEvent.mouseLocation
   hover=abs(p.x-s.frame.midX)<(island.width/2) && p.y<=s.frame.maxY && p.y>s.frame.maxY-(hover ? island.notch+island.extra:max(12,island.notch))
  }
  island.track(NSEvent.mouseLocation,hover || (verifyVideo && !videos.isEmpty))
  if ticks%3==1 && (hidePlayer || hideAlerts || hideSource || isTest) {updateContext()}
  if ticks%3==0{consume()}
  if ticks%15==0{scanRetries()}
  if ticks%15==1 && !checking && activity != 0 && !isTest {
   checking=true
   DispatchQueue.global(qos:.utility).async{
    let busy=self.codex.scan()
    DispatchQueue.main.async{self.codexBusy=busy;self.checking=false}
   }
  }
  if ticks%50==0{heartbeat();if hasSpotify {checkSpotify(false)}}
  if ticks%20==0{
   if !isTest && mode != 0 {music.check(false)}
   if access != AXIsProcessTrusted(){access=AXIsProcessTrusted()}
   if NSRunningApplication.runningApplications(withBundleIdentifier:"com.spotify.client").isEmpty{player=Display()}
  }
  if ticks%8==0 && access && !scanning && !isTest {
   scanning=true
   DispatchQueue.global(qos:.utility).async{
    let e=desktop()
    DispatchQueue.main.async{
     self.scanning=false
     if e==5 {self.jobs["desktop"]=Date().addingTimeInterval(4)}
     if [4,6,7,8].contains(e){self.jobs["desktop"]=nil}
     if e != 4 || self.lastAX != 4 {self.refresh(e)}
     self.lastAX=e
    }
   }
  }
  if verifyVideo && !videos.isEmpty {hover=true}
  refresh()
  if verifyVideo && ticks%10==0 {
   let d=island.content
   if island.panel.isVisible && island.open && island.visible && d.kind==1 && !d.isMusic && !videos.isEmpty {
    if !reportedVideo {
     print("PASS live YouTube panel",d.browser,"title",!d.title.isEmpty,"channel",!d.detail.isEmpty,"thumbnail",!d.art.isEmpty,"working",codexBusy || !jobs.isEmpty)
     fflush(stdout);reportedVideo=true
    }
   }else if reportedVideo && videos.isEmpty && (island.target.kind != 1 || island.target.isMusic){
    print("PASS live YouTube dismissal");fflush(stdout);reportedVideo=false
   }
  }
 }
 func refresh(_ e:Int32=0){
  if let end=clearSpotifyAt,end<=Date(){clearSpotifyAt=nil;player=Display()}
  videos=videos.filter{$0.value.1.timeIntervalSinceNow > -9}
  if playingVideo != !videos.isEmpty {playingVideo = !videos.isEmpty}
  music.tick()
  var media=Display.preferred([(player,stamp),(music.track,music.stamp)] + Array(videos.values))
  if testMedia{media=Display(kind:1,title:"Night Walk",detail:"Preview",spotify:true,preview:true)}
  let rules=VisibilityRules(hidePlayer:hidePlayer,hideAlerts:hideAlerts,hideAtSource:hideSource)
  let viewing=(youtubeFocus[media.browser]?.1.timeIntervalSinceNow ?? -100) > -10
  let hidden=rules.hidesMedia(fullScreen:fullScreen,spotify:media.spotify,appleMusic:media.appleMusic,app:frontID,browser:media.browser,youtubeActive:viewing)
  let show=(testMedia || (media.kind==1 && (mode==2 || (mode==1 && hover)))) && !hidden
  jobs=jobs.filter{$0.value>Date()}
  started=started.filter{$0.value.timeIntervalSinceNow > -1800}
  retrying.formIntersection(started.keys)
  let working=demoJob || (!testMedia && (codexBusy || !jobs.isEmpty) && (activity==2 || (activity==1 && hover)))
  // Only an eligible Claude job can take over playback. Codex stays secondary.
  let claudeFirst=preferClaude && !jobs.isEmpty
  if working && (!show || demoJob || claudeFirst) {
   let label = demoJob || !jobs.isEmpty ? "Claude working":"Codex working"
   media=Display(kind:5,title:label,mascot:mascot)
  }
  let retryVisible = !demoJob && !testMedia && !retrying.isDisjoint(with:jobs.keys)
      && !(hideAlerts && fullScreen) && (retryBannerUntil>Date() || (working && (!show || claudeFirst)))
  if retryVisible {media=Display(kind:9,title:"Claude retrying",mascot:mascot)}
  let k=step(ProcessInfo.processInfo.systemUptime,e,3.8,(show || working || retryVisible) ? 1:0)
  if k>=2 && (prev != k || (e==k && Date().timeIntervalSince(lastSound)>1.5)){play();lastSound=Date()}
  if k<2 || k != prev || e==k {suppressedAlert=false}
  if k>=2 && fullScreen && hideAlerts {suppressedAlert=true}
  prev=k
  if suppressedAlert {island.show(show || working ? media:Display());return}
  switch k{
  case 9:island.show(Display(kind:9,title:"Claude failed.",mascot:mascot))
  case 2:island.show(Display(kind:k,title:"Claude finished."))
  case 3:island.show(Display(kind:k,title:"Claude has a question."))
  case 4:island.show(Display(kind:k,title:"Claude needs permission."))
  case 1:island.show(media)
  default:island.show(Display())
  }
 }
 var lastSound=Date.distantPast
 func demo(){
  testMedia=true;refresh()
  DispatchQueue.main.asyncAfter(deadline:.now()+1.6){self.refresh(2)}
  DispatchQueue.main.asyncAfter(deadline:.now()+7.4){self.testMedia=false;self.refresh()}
 }
}
struct ModeControl:View {
 let label:String
 @Binding var selection:Int
 private let labels=["Off","On hover","Always"]
 var body:some View {
  HStack(spacing:0){
   ForEach(0..<3,id:\.self){i in
    Button{selection=i}label:{
     Text(labels[i]).font(.system(size:12,weight:.medium)).lineLimit(1)
      .foregroundStyle(selection==i ? Color.white:Color.primary)
      .frame(width:[46,82,70][i],height:23)
      .background(selection==i ? accent:Color.clear,in:RoundedRectangle(cornerRadius:7))
      .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(label+", "+labels[i])
     .accessibilityAddTraits(selection==i ? .isSelected:[])
   }
  }.padding(3).background(Color.primary.opacity(0.08))
   .clipShape(RoundedRectangle(cornerRadius:10)).fixedSize()
 }
}
struct SettingsView:View{
 @ObservedObject var model:Model
 @ObservedObject var music:AppleMusic
 init(model:Model){self.model=model;self.music=model.music}
 func row<Content:View>(_ symbol:String,_ title:String,_ detail:String,@ViewBuilder controls:()->Content)->some View {
  HStack(spacing:13){
   Image(systemName:symbol).font(.system(size:16,weight:.medium)).frame(width:34,height:34).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
   VStack(alignment:.leading,spacing:4){Text(title).font(.system(size:14,weight:.semibold));Text(detail).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2)}
   Spacer(minLength:6);controls()
  }.padding(.horizontal,16).frame(height:62)
 }
 func group<Content:View>(@ViewBuilder _ body:()->Content)->some View{
  VStack(spacing:0){body()}.background(.background,in:RoundedRectangle(cornerRadius:17)).overlay(RoundedRectangle(cornerRadius:17).stroke(.primary.opacity(0.09)))
 }
 var body:some View {
  ScrollView{
  VStack(alignment:.leading,spacing:14){
   HStack{
    VStack(alignment:.leading,spacing:4){Text("Better Notifs").font(.system(size:32,weight:.bold,design:.rounded));Text("Claude alerts and Now Playing").foregroundStyle(.secondary)}
    Spacer()
    VisibilityButton(model:model)
    Button{model.demo()}label:{Label("Preview",systemImage:"play.fill").padding(.horizontal,6)}.controlSize(.large).buttonStyle(.borderedProminent).tint(accent)
   }
   ZStack(alignment:.top){
    RoundedRectangle(cornerRadius:18).fill(LinearGradient(colors:[Color(red:0.51,green:0.18,blue:0.07),Color(red:0.91,green:0.38,blue:0.12),Color(red:1,green:0.65,blue:0.32)],startPoint:.topLeading,endPoint:.bottomTrailing))
    Flare().fill(.black).frame(width:232,height:62)
    HStack(spacing:7){Image(systemName:"checkmark").foregroundStyle(tangerine).font(.headline);Text("Claude finished.").foregroundStyle(.white).font(.system(size:13,weight:.semibold))}.padding(.top,34)
   }.frame(height:80)
   group{
    row("speaker.wave.2","Alert sound",""){Picker("",selection:$model.sound){ForEach(sounds+["Silent"],id:\.self){Text($0).tag($0)};if let c=model.custom{Text(URL(fileURLWithPath:c).lastPathComponent).tag("Custom")}}.labelsHidden().frame(width:135);Button("Choose file…"){model.choose()};Button{model.play()}label:{Image(systemName:"play.fill")}.help("Play sound")}
    Divider().padding(.leading,63)
    row("waveform","Now Playing",model.playingVideo ? (model.mode==1 ? "YouTube playing · hover over the notch":"YouTube playing"):"Spotify, Apple Music and YouTube"){ModeControl(label:"Now Playing",selection:$model.mode)}
   }
   group{
    row("ellipsis","Working","Claude and Codex"){
     Picker("",selection:$model.mascot){ForEach(["Goose","Duck","Frog"],id:\.self){Text($0).tag($0)}}.labelsHidden().frame(width:84)
     Button{model.demoActivity()}label:{Image(systemName:"play.fill")}.help("Preview working animation")
     ModeControl(label:"Working",selection:$model.activity)
    }
   }
   Text("Connections").font(.system(size:17,weight:.semibold)).padding(.bottom,-6)
   group{
    row("music.note.list","Apple Music",music.status){
     if music.allowed {Image(systemName:"checkmark.circle.fill").foregroundStyle(tangerine).font(.title2)}
     else{Button(music.denied ? "Open Settings":"Connect"){if music.denied{model.openAutomation()}else{music.check(true)}}.disabled(music.checking)}
    }
    Divider().padding(.leading,63)
    if model.hasSpotify {
     row("music.note","Spotify",model.spotifyStatus){
      if model.spotifyAllowed {Image(systemName:"checkmark.circle.fill").foregroundStyle(tangerine).font(.title2)}
      else{Button(model.spotifyDenied ? "Open Settings":"Connect"){if model.spotifyDenied{model.openAutomation()}else{model.checkSpotify(true)}}.disabled(model.spotifyChecking)}
     }
     Divider().padding(.leading,63)
    }
    if model.hasCode {
    row("terminal","Claude Code",model.connected ? "Connected · restart existing sessions":"Connect to receive alerts"){
     Button(model.connected ? "Disconnect":"Connect"){model.configureCode(!model.connected)}
    }
    Divider().padding(.leading,63)
    }
    if model.hasDesktop {
    row("macwindow","Claude Desktop",model.access ? "Accessibility enabled · watches the main window":"Allow Accessibility to show Claude activity and alerts"){
     if model.access{Image(systemName:"checkmark.circle.fill").foregroundStyle(tangerine).font(.title2)}else{Button("Open Settings"){_ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary);NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)}}
    }
    Divider().padding(.leading,63)
    }
    row("globe","Claude web & YouTube",model.browserDetail){
     Button(model.confirmed.isEmpty ? "Set up browsers…":"Manage browsers…"){model.browserWizard()}.disabled(model.browsers.isEmpty)
    }
   }
   Text(model.notice.isEmpty ? "Reopen settings from the Dock or the checkmark in the menu bar.":model.notice).font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).frame(height:36,alignment:.topLeading)
  }.padding(.horizontal,26).padding(.top,14).padding(.bottom,10).frame(minWidth:620,idealWidth:640,maxWidth:800)}.frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(nsColor:.windowBackgroundColor))
 }
}
class App:NSObject,NSApplicationDelegate{
 var model:Model!,window:NSWindow!,item:NSStatusItem!
 func applicationDidFinishLaunching(_ n:Notification){
  // Draw from the bundled bytes so a cached Launch Services icon cannot
  // override the running app's Dock tile after an in-place update.
  if let resource=Bundle.main.url(forResource:"Tangerine",withExtension:"icns"),
     let data=try? Data(contentsOf:resource),let icon=NSImage(data:data) {
   NSApp.applicationIconImage=icon
   let tile=NSApp.dockTile
   let view=NSImageView(frame:NSRect(origin:.zero,size:tile.size))
   view.imageScaling = .scaleProportionallyUpOrDown
   view.image=icon
   tile.contentView=view
   tile.display()
   if let root=ProcessInfo.processInfo.environment["BN_TEST_ROOT"] {
    let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:bitmap)
    let sample=bitmap.colorAt(x:bitmap.pixelsWide/2,y:bitmap.pixelsHigh*4/5)!.usingColorSpace(.sRGB)!
    precondition(sample.redComponent>0.8 && sample.greenComponent<0.7 && sample.blueComponent<0.45)
    try! fm.createDirectory(atPath:root,withIntermediateDirectories:true)
    try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:root).appendingPathComponent("dock.png"))
    print("PASS orange Dock tile")
   }
  }
  model=Model();model.setup()
  item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
  let icon=NSImage(size:NSSize(width:18,height:18),flipped:false){ _ in
   NSColor.black.setFill()
   NSBezierPath(roundedRect:NSRect(x:0.5,y:0.5,width:17,height:17),xRadius:5,yRadius:5).fill()
   NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
   let path=NSBezierPath()
   path.move(to:NSPoint(x:4.7,y:9.1));path.line(to:NSPoint(x:7.7,y:6.1));path.line(to:NSPoint(x:13.3,y:12.1))
   path.lineWidth=2.1;path.lineCapStyle = .round;path.lineJoinStyle = .round;path.stroke()
   return true
  }
  icon.isTemplate=true;icon.accessibilityDescription="Better Notifs"
  item.button?.image=icon
  item.button?.toolTip="Better Notifs"
  item.button?.setAccessibilityLabel("Better Notifs")
  item.isVisible=true
  let menu=NSMenu()
  for (label,sel,key) in [("Open Better Notifs",#selector(show),","),("Preview alert",#selector(preview),""),("Preview failure",#selector(previewFailure),""),("Quit Better Notifs",#selector(quit),"q")]{let it=menu.addItem(withTitle:label,action:sel,keyEquivalent:key);it.target=self}
  item.menu=menu
  let bar=NSMenu()
  let applicationMenu=NSMenu(title:"Better Notifs")
  bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=applicationMenu
  applicationMenu.addItem(withTitle:"Settings…",action:#selector(show),keyEquivalent:",").target=self
  applicationMenu.addItem(.separator())
  applicationMenu.addItem(withTitle:"Hide Better Notifs",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
  applicationMenu.addItem(withTitle:"Quit Better Notifs",action:#selector(quit),keyEquivalent:"q").target=self
  let windows=NSMenu(title:"Window")
  bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=windows
  windows.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
  windows.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
  NSApp.mainMenu=bar
  NSApp.windowsMenu=windows
  window=NSWindow(contentRect:.zero,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
  window.title="Better Notifs";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isReleasedWhenClosed=false
  let host=NSHostingView(rootView:SettingsView(model:model));window.contentView=host;window.collectionBehavior=[.fullScreenPrimary];window.contentMinSize=NSSize(width:620,height:762);window.setContentSize(NSSize(width:640,height:778));window.center()
  show()
  NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.activeSpaceDidChangeNotification,object:nil,queue:.main){[weak self] _ in
   self?.model.island.restore()
  }
  NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main){[weak self] _ in self?.model.island.position()}
  if CommandLine.arguments.contains("--demo"){model.demo()}
  if ProcessInfo.processInfo.environment["BN_TEST_ROOT"] != nil {
   precondition(NSApp.activationPolicy() == .regular && item.isVisible && item.button?.image != nil)
   window.performClose(nil)
   precondition(!window.isVisible && item.isVisible)
   _=applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
   precondition(window.isVisible)
   window.performClose(nil)
   menu.performActionForItem(at:0)
   precondition(window.isVisible)
   window.setContentSize(window.contentMinSize)
   host.layoutSubtreeIfNeeded()
   precondition(host.bounds.width==620)
   if let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds) {
    host.cacheDisplay(in:host.bounds,to:rep)
    try? rep.representation(using:.png,properties:[:])?.write(to:support.appendingPathComponent("settings.png"))
   }
   print("PASS Dock and menu bar reopen settings")
   if let trigger=ProcessInfo.processInfo.environment["BN_TRIGGER"]{
    Timer.scheduledTimer(withTimeInterval:0.1,repeats:true){timer in
     if fm.fileExists(atPath:trigger){timer.invalidate();runTests(self.model)}
    }
   }else{runTests(model)}
  }
 }
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
 @objc func show(){
  NSApp.activate(ignoringOtherApps:true)
  if window.isMiniaturized {window.deminiaturize(nil)}
  window.makeKeyAndOrderFront(nil)
 }
 @objc func previewFailure(){model.refresh(9)}
 @objc func preview(){model.demo()}
 @objc func quit(){NSApp.terminate(nil)}
}
func runTests(_ model:Model){
 let url=support.appendingPathComponent("settings.json")
 try! fm.createDirectory(at:inbox,withIntermediateDirectories:true)
 let test:Dict=["unrelated":true,"hooks":["Stop":[["hooks":[["type":"command","command":"echo preserved"]]]]]]
 try! json(test).write(to:url)
 try! config(url,enabled:true);try! config(url,enabled:true)
 precondition(hooksPresent(url))
 try! installBridge();try! stageExtension()
 for b in Browser.all {try! register(b,at:support);try! register(b,at:support)
  let path=support.appendingPathComponent(b.folder+"/NativeMessagingHosts/local.betternotifs.bridge.json")
  let host=try! JSONSerialization.jsonObject(with:Data(contentsOf:path)) as! Dict
  precondition(host["path"] as? String == bridge.path)
 }
 print("PASS automatic setup and repeat registration",Browser.all.count)
 let hooked=try! String(contentsOf:url,encoding:.utf8)
 precondition(hooked.components(separatedBy:"bn-bridge").count==hookSpecs.count+1)
 try! config(url,enabled:false)
 precondition(tryEqual(url,test))
 print("PASS hook install, idempotency, removal and preservation")
 let r=VisibilityRules(hidePlayer:false,hideAlerts:false,hideAtSource:true)
 precondition(r.hidesMedia(fullScreen:false,spotify:true,app:spotifyID,browser:"",youtubeActive:false))
 precondition(!r.hidesMedia(fullScreen:false,spotify:true,app:"Dia",browser:"",youtubeActive:true))
 precondition(r.hidesMedia(fullScreen:false,spotify:false,app:"Dia",browser:"Dia",youtubeActive:true))
 precondition(!r.hidesMedia(fullScreen:false,spotify:false,app:"Dia",browser:"Dia",youtubeActive:false))
 precondition(!r.hidesMedia(fullScreen:false,spotify:false,app:"Other",browser:"Dia",youtubeActive:true))
 print("PASS Spotify foreground and YouTube tab switching")
 for choice in 0...2 {
  let view=NSHostingView(rootView:ModeControl(label:"Working",selection:.constant(choice)))
  precondition(view.fittingSize==NSSize(width:204,height:29))
 }
 print("PASS fixed control bounds for Off, On hover and Always")
 let retry=Data(#"{"type":"system","subtype":"api_error","retryAttempt":9,"maxRetries":10,"timestamp":"2026-12-17T09:08:09.000Z"}"#.utf8)
 let final=Data(#"{"type":"assistant","isApiErrorMessage":true,"timestamp":"2026-12-17T09:08:44.000Z"}"#.utf8)
 let recovered=Data(#"{"type":"assistant","timestamp":"2026-12-17T09:08:44.000Z"}"#.utf8)
 precondition(ClaudeRetry.status(retry,since:.distantPast) == .retry)
 precondition(ClaudeRetry.status(retry+Data([10])+final,since:.distantPast) == .failed)
 precondition(ClaudeRetry.status(retry+Data([10])+recovered,since:.distantPast) == .normal)
 precondition(ClaudeRetry.status(final,since:.distantFuture) == .normal)
 let request=Data(#"{"type":"api-request","querySource":"repl_main_thread","requestDigest":"one","timestamp":"2026-12-17T09:21:51.403Z"}"#.utf8)
 let repeated=Data(#"{"type":"api-request","querySource":"repl_main_thread","requestDigest":"one","timestamp":"2026-12-17T09:22:27.986Z"}"#.utf8)
 let different=Data(#"{"type":"api-request","querySource":"repl_main_thread","requestDigest":"two","timestamp":"2026-12-17T09:22:27.986Z"}"#.utf8)
 let nl=Data([10])
 precondition(ClaudeRetry.status(request+nl+different,since:.distantPast) == .normal)
 precondition(ClaudeRetry.status(request+nl+recovered+nl+repeated,since:.distantPast) == .normal)
 precondition(ClaudeRetry.status(request+nl+repeated,since:.distantPast) == .retry)
 precondition(ClaudeRetry.status(request+nl+repeated+nl+final,since:.distantPast) == .failed)
 let queued=Data(#"{"type":"user","timestamp":"2026-12-17T09:22:44.077Z"}"#.utf8)
 let handoff=final+nl+queued
 precondition(ClaudeRetry.status(handoff,since:.distantPast) == .normal)
 precondition(ClaudeRetry.recentFailure(handoff,since:.distantPast) != nil)
 precondition(ClaudeRetry.recentFailure(handoff,since:.distantFuture) == nil)
 print("PASS interactive retries, queued prompt, recovery, terminal error and stale event filtering")
 let fixture=Island()
 fixture.open=true;fixture.visible=true
 fixture.content=Display(kind:1,title:"Night Walk",detail:"Sample clip",channel:"0123456789abcdef",paused:true,position:42,duration:100)
 fixture.target=fixture.content
 let bounds=fixture.panel.frame
 fixture.track(NSPoint(x:bounds.midX,y:bounds.maxY-fixture.notch-55),true)
 precondition(fixture.controls && !fixture.panel.ignoresMouseEvents && fixture.highlighted==1)
 for (x,index) in [(-46,0),(46,2),(23,nil),(0,1)] as [(Int,Int?)] {
  fixture.track(NSPoint(x:bounds.midX+CGFloat(x),y:bounds.maxY-fixture.notch-55),true)
  precondition(fixture.highlighted==index)
 }
 fixture.track(NSPoint(x:bounds.midX,y:bounds.maxY-fixture.notch-20),true)
 precondition(fixture.highlighted==nil)
 print("PASS per-button hover and no idle highlight")
 // Start this snapshot at the final layout, independent of animation timing.
 fixture.panel.contentView=IslandHost(rootView:IslandView(state:fixture))
 fixture.panel.orderFrontRegardless()
 DispatchQueue.main.asyncAfter(deadline:.now()+0.38){
 let host=fixture.panel.contentView!
 host.layoutSubtreeIfNeeded()
 let snapshot=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
 host.cacheDisplay(in:host.bounds,to:snapshot)
 try! snapshot.representation(using:.png,properties:[:])!.write(to:support.appendingPathComponent("controls.png"))
 fixture.track(NSPoint(x:bounds.midX,y:bounds.maxY),false)
 precondition(!fixture.controls && fixture.panel.ignoresMouseEvents)
 fixture.panel.orderOut(nil)
 model.spotifyPlaying("First","Artist")
 var first=model.player;first.paused=true
 fixture.show(first)
 let serial=fixture.serial
 model.spotifyStopped()
 precondition(model.player.title=="First" && model.clearSpotifyAt != nil)
 model.spotifyPlaying("Next","Artist")
 var next=model.player;next.paused=true
 fixture.show(next)
 precondition(fixture.open && fixture.visible && fixture.serial==serial && fixture.content.title=="Next" && model.clearSpotifyAt==nil)
 model.player=Display();model.stamp=Date.distantPast
 print("PASS Spotify transient stop and skip without retracting")
 let scale=CGFloat(snapshot.pixelsHigh)/host.bounds.height
 let y=Int((fixture.notch+39.5)*scale)
 let progress=(0..<snapshot.pixelsWide).filter { x in
  guard let c=snapshot.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else{return false}
  return c.alphaComponent>0.8 && c.redComponent>0.8 && c.blueComponent<0.5
 }
 precondition(abs(CGFloat(progress.count)/scale-(fixture.width-52)*0.42)<4)
 print("PASS 42% progress rendered")
 }
 for verb in ["play","pause","previous track","next track"] where model.hasSpotify || NSWorkspace.shared.urlForApplication(withBundleIdentifier:spotifyID) != nil {
  var error:NSDictionary?
  precondition(NSAppleScript(source:"tell application id \"com.spotify.client\" to "+verb)?.compileAndReturnError(&error)==true)
 }
 print("PASS hover controls, click-through and Spotify command compilation")
 let p=model.island.panel
 func check(_ t:Double,_ k:Int32){
  DispatchQueue.main.asyncAfter(deadline:.now()+t){
   precondition(model.island.target.kind==k && model.island.content.kind==k && model.island.open && p.isVisible)
   precondition(p.frame.maxY==model.island.screen!.frame.maxY)
   if k==2 {precondition(model.audio != nil && model.notice.isEmpty)}
   if k==1 && t==1 {precondition(model.island.meter.bars.contains(where:{$0>0}))}
   let v=p.contentView!,rep=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
   v.cacheDisplay(in:v.bounds,to:rep)
   try! rep.representation(using:.png,properties:[:])!.write(to:support.appendingPathComponent("panel-\(k).png"))
   let y=Int((model.island.notch+5)*CGFloat(rep.pixelsHigh)/v.bounds.height)
   let black=(0..<rep.pixelsWide).filter{(rep.colorAt(x:$0,y:y)?.alphaComponent ?? 0)>0.9}
   let rendered=CGFloat(black.count)*v.bounds.width/CGFloat(rep.pixelsWide)
   precondition(abs(rendered-(model.island.width-20))<3)
   let scale=CGFloat(rep.pixelsHigh)/v.bounds.height
   for inset in [2,8,16] {
    let x=rep.pixelsWide/2+Int((model.island.width/2-19)*scale)
    let color=rep.colorAt(x:x,y:Int((model.island.notch+CGFloat(inset))*scale))!.usingColorSpace(.sRGB)!
    precondition(color.alphaComponent==1 && color.redComponent==0 && color.greenComponent==0 && color.blueComponent==0)
   }
   print("PASS opaque black panel",k,"width",rendered,"pt")
  }
 }
 model.hidePlayer=false;model.hideAlerts=false;model.hideSource=false
 model.demo();check(1,1);check(2.8,2);check(6.6,1)
 if let trigger=ProcessInfo.processInfo.environment["BN_TRIGGER"] {
  try! Data().write(to:URL(fileURLWithPath:trigger+".ready"))
  DispatchQueue.main.asyncAfter(deadline:.now()+1.05){
   model.hidePlayer=true
   precondition(model.fullScreen && model.island.target.kind==0)
   print("PASS full-screen media hidden")
  }
  DispatchQueue.main.asyncAfter(deadline:.now()+2.95){
   model.hideAlerts=true
   precondition(model.fullScreen && model.island.target.kind==0)
  }
  DispatchQueue.main.asyncAfter(deadline:.now()+3.95){
   model.hidePlayer=false
   precondition(model.island.target.kind==1)
   print("PASS hidden alert leaves permitted media visible")
  }
  DispatchQueue.main.asyncAfter(deadline:.now()+4.4){model.hideAlerts=false}
 }
 DispatchQueue.main.asyncAfter(deadline:.now()+8.1){
  precondition(!p.isVisible);print("PASS dismissal and sound start")
  let originalMode=model.mode,originalActivity=model.activity
  model.hover=true;model.codexBusy=true
  model.videos["test"]=(Display(kind:1,title:"Playback",preview:true),Date())
  model.refresh()
  if originalMode != 0 {precondition(model.island.target.kind==1)}
  if originalMode != 0 && originalActivity != 0 {
   model.jobs["code"]=Date().addingTimeInterval(30)
   model.preferClaude=true
   precondition(model.island.target.title=="Claude working")
   model.preferClaude=false
   precondition(model.island.target.kind==1)
   model.preferClaude=true
   model.jobs.removeAll();model.refresh()
   precondition(model.island.target.kind==1)
   print("PASS Claude priority, override and playback restoration")
  }
  model.videos.removeAll();model.refresh()
  if originalActivity != 0 {precondition(model.island.target.kind==5)}
  model.hover=false;model.codexBusy=false
  print("PASS playback priority and working indicator restoration")
  model.demoActivity()
  DispatchQueue.main.asyncAfter(deadline:.now()+0.8){
   precondition(model.island.content.kind==5 && model.island.open)
   for name in ["Goose","Duck","Frog","GooseFailed","DuckFailed","FrogFailed"]{
    let u=Bundle.main.url(forResource:name,withExtension:"gif",subdirectory:"Animations")!
    let rep=NSBitmapImageRep(data:try! Data(contentsOf:u))!
    precondition((rep.value(forProperty:.frameCount) as? Int ?? 0)>1 && rep.hasAlpha)
   }
   let start=Data(#"{"type":"event_msg","payload":{"type":"task_started"}}"#.utf8)
   let stop=Data(#"{"type":"event_msg","payload":{"type":"task_complete"}}"#.utf8)
   precondition(CodexActivity.status(start,previous:false) && !CodexActivity.status(stop,previous:true))
   print("PASS working animation, transparent GIFs and Codex activity")
   model.demoJob=false;model.hideAlerts=false
   model.jobs["code"]=Date().addingTimeInterval(60)
   model.started["code"]=Date()
   model.applyRetry(.retry,key:"code");model.refresh()
   precondition(model.island.target.kind==9 && model.island.target.title=="Claude retrying")
   let until=model.retryBannerUntil
   model.applyRetry(.retry,key:"code")
   precondition(model.retryBannerUntil==until)
   model.applyRetry(.normal,key:"code");model.refresh()
   precondition(model.island.target.kind != 9)
   print("PASS retry animation, deduplication and recovery")
   try! json(["kind":"failed"]).write(to:inbox.appendingPathComponent("failure-0.json"))
   model.consume()
   precondition(model.jobs["code"]==nil && model.island.target.kind==9 && model.island.target.mascot==model.mascot)
   print("PASS failed turn clears working and selects failure companion")
   DispatchQueue.main.asyncAfter(deadline:.now()+0.85) {
    precondition(model.island.content.kind==9 && model.island.visible)
    let view=model.island.panel.contentView!
    let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:bitmap)
    try! bitmap.representation(using:.png,properties:[:])!.write(to:support.appendingPathComponent("failed.png"))
    print("PASS failure alert visible")
    NSApp.terminate(nil)
   }
  }
 }
}
func tryEqual(_ url:URL,_ expected:Dict)->Bool{
 let value=try! JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! NSDictionary
 return value.isEqual(to:expected)
}
#if MEDIA_TESTS
runMediaTests()
#else
let app=NSApplication.shared
let delegate=App()
app.delegate=delegate;app.setActivationPolicy(.regular);app.run()
#endif
