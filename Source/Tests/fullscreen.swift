import AppKit
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let w=NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:500),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
w.backgroundColor=NSColor(srgbRed:0.1,green:0.18,blue:0.19,alpha:1)
w.title="Better Notifs · Full-screen test"
w.collectionBehavior=[.fullScreenPrimary]
let label=NSTextField(labelWithString:"Testing Better Notifs in full screen…")
label.font=NSFont.systemFont(ofSize:19,weight:.medium);label.textColor = .white
label.frame=NSRect(x:0,y:220,width:800,height:40);label.alignment = .center;label.autoresizingMask=[.minXMargin,.maxXMargin,.minYMargin,.maxYMargin]
w.contentView!.addSubview(label)
w.center();w.makeKeyAndOrderFront(nil);app.activate(ignoringOtherApps:true)
let proc=Process()
proc.executableURL=URL(fileURLWithPath:"Better Notifs.app/Contents/MacOS/Better Notifs")
proc.environment=ProcessInfo.processInfo.environment.merging(["BN_TEST_ROOT":FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path]){_,new in new}
let flag=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
proc.environment?["BN_TRIGGER"]=flag.path
try! proc.run()
var hits=0
NotificationCenter.default.addObserver(forName:NSWindow.didEnterFullScreenNotification,object:w,queue:.main){_ in
 print("Fullscreen entered",w.styleMask.contains(.fullScreen),w.frame)
 try! Data().write(to:flag)
 // Start timing after the child has finished setup and started playback.
 Timer.scheduledTimer(withTimeInterval:0.02,repeats:true){timer in
  guard FileManager.default.fileExists(atPath:flag.path+".ready") else{return}
  timer.invalidate()
  sampleOverlay()
 }
}
func sampleOverlay(){
 for t in [0.9,1.52,2.7,3.7,4.9,6.9]{
  DispatchQueue.main.asyncAfter(deadline:.now()+t){
   let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as! [[String:Any]]
   let front=list.firstIndex{($0["kCGWindowOwnerPID"] as? Int32)==proc.processIdentifier && ($0["kCGWindowLayer"] as? Int)==Int(NSWindow.Level.screenSaver.rawValue)}
   let back=list.firstIndex{($0["kCGWindowNumber"] as? Int)==w.windowNumber}
   let hidden=t==1.52 || t==3.7
   if let back, (hidden ? front==nil : (front ?? Int.max)<back),w.styleMask.contains(.fullScreen),app.isActive {hits+=1;print("PASS full-screen overlay",hidden ? "hidden":"visible",t)}
   else {print("FAIL",front as Any,back as Any,app.isActive)}
  }
 }
}
DispatchQueue.main.asyncAfter(deadline:.now()+2){app.activate(ignoringOtherApps:true);w.makeKeyAndOrderFront(nil)}
DispatchQueue.main.asyncAfter(deadline:.now()+2.5){w.toggleFullScreen(nil)}
DispatchQueue.main.asyncAfter(deadline:.now()+16){print("Overlay checks passed",hits);if hits != 6 || proc.isRunning || proc.terminationStatus != 0 {exit(1)};app.terminate(nil)}
app.run()
