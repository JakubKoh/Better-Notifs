import AppKit
import CoreAudio
import SwiftUI
import AVFoundation
@_silgen_name("bn_samples") func samples(_ pointer:UnsafePointer<Float>,_ n:Int)
@_silgen_name("bn_level") func level()->Float

@available(macOS 14.2,*)
private final class Tap {
 var tap:AudioObjectID=0, device:AudioObjectID=0, io:AudioDeviceIOProcID?
 let queue=DispatchQueue(label:"local.betternotifs.levels")
 static func sources(spotify:Bool,browser:String)->[AudioObjectID] {
  var address=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
  var size:UInt32=0
  let sys=AudioObjectID(kAudioObjectSystemObject)
  guard AudioObjectGetPropertyDataSize(sys,&address,0,nil,&size)==0 else{return []}
  var ids=[AudioObjectID](repeating:0,count:Int(size)/4)
  guard AudioObjectGetPropertyData(sys,&address,0,nil,&size,&ids)==0 else{return []}
  let names=spotify ? ["com.spotify.client"] : (browser.isEmpty ? ["com.google.chrome","company.thebrowser.browser","company.thebrowser.dia","com.brave.browser","com.microsoft.edgemac"]:[browser.lowercased()])
  // Dia and Arc share a helper bundle ID. Resolve the owning app even for
  // audio services which Launch Services doesn't list as running apps.
  let owner=spotify ? "com.spotify.client":browser
  let roots=NSWorkspace.shared.runningApplications.compactMap { app -> String? in
   guard !owner.isEmpty,app.bundleIdentifier?.lowercased()==owner.lowercased(),
         let url=app.bundleURL else{return nil}
   return url.resolvingSymlinksInPath().path+"/Contents/"
  }
  return ids.filter{ id in
   var pidKey=AudioObjectPropertyAddress(mSelector:kAudioProcessPropertyPID,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
   var pid:pid_t=0,bytes=UInt32(MemoryLayout<pid_t>.size)
   if !roots.isEmpty,AudioObjectGetPropertyData(id,&pidKey,0,nil,&bytes,&pid)==0,pid>0 {
    var path=[CChar](repeating:0,count:4096)
    if proc_pidpath(pid,&path,4096)>0 {
     let executable=String(cString:path)
     return roots.contains{executable.hasPrefix($0)}
    }
   }
   var key=AudioObjectPropertyAddress(mSelector:kAudioProcessPropertyBundleID,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
   var name:Unmanaged<CFString>?
   var n=UInt32(MemoryLayout.size(ofValue:name))
   guard AudioObjectGetPropertyData(id,&key,0,nil,&n,&name)==0,let value=name?.takeRetainedValue() else{return false}
   let bundle=(value as String).lowercased()
   return names.contains{bundle==$0 || bundle.hasPrefix($0+".")}
  }.sorted()
 }
 func start(_ sources:[AudioObjectID])->Bool {
  guard !sources.isEmpty else{return false}
  let desc=CATapDescription(monoMixdownOfProcesses:sources)
  desc.name="Better Notifs waveform";desc.isPrivate=true;desc.muteBehavior = .unmuted
  guard AudioHardwareCreateProcessTap(desc,&tap)==0 else{return false}
  let config:[String:Any]=[kAudioAggregateDeviceNameKey:"Better Notifs meter",kAudioAggregateDeviceUIDKey:UUID().uuidString,kAudioAggregateDeviceIsPrivateKey:true,kAudioAggregateDeviceTapAutoStartKey:true,kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:desc.uuid.uuidString]]]
  guard AudioHardwareCreateAggregateDevice(config as CFDictionary,&device)==0 else{return false}
  guard AudioDeviceCreateIOProcIDWithBlock(&io,device,queue,{_,buffers,_,_,_ in
   let b=buffers.pointee.mBuffers
   if let data=b.mData {samples(data.assumingMemoryBound(to:Float.self),Int(b.mDataByteSize)/4)}
  })==0 else{return false}
  return AudioDeviceStart(device,io)==0
 }
 deinit{
  if let io{AudioDeviceStop(device,io);AudioDeviceDestroyIOProcID(device,io)}
  if device != 0 {AudioHardwareDestroyAggregateDevice(device)}
  if tap != 0 {AudioHardwareDestroyProcessTap(tap)}
 }
}
final class Meter:ObservableObject{
 @Published var bars=[CGFloat](repeating:0,count:7)
 private let queue=DispatchQueue(label:"local.betternotifs.tap")
 private var tap:AnyObject?,timer:Timer?,key="",preview:AVAudioPlayer?
 private var attempted:[AudioObjectID]?
 var failure:(()->Void)?
 // Run only on queue. Browsers can recreate their audio service mid-track.
 private func connect(_ d:Display,_ next:String){
  if #available(macOS 14.2,*) {
   let ids=Tap.sources(spotify:d.spotify,browser:d.browser)
   if attempted==ids{return}
   attempted=ids
   tap=nil
   let source=Tap()
   if source.start(ids){tap=source;return}
  }
  DispatchQueue.main.async{if self.key==next {self.failure?()}}
 }
 func select(_ d:Display){
  let next=d.kind==1 ? (d.preview ? "preview":d.spotify ? "spotify":"web"+d.browser):""
  if key==next{return}
  key=next
  timer?.invalidate();timer=nil;preview?.stop();preview=nil
  bars=Array(repeating:0,count:7)
  queue.async{
   self.tap=nil;self.attempted=nil
   _=level()
   guard !next.isEmpty && !d.preview else{return}
   self.connect(d,next)
  }
  if next.isEmpty{return}
  if d.preview {
   preview=try? AVAudioPlayer(contentsOf:URL(fileURLWithPath:"/System/Library/Sounds/Hero.aiff"))
   preview?.isMeteringEnabled=true;preview?.volume=0.16;preview?.play()
  }
  var ticks=0,reported=false
  let verify=CommandLine.arguments.contains("--verify-youtube") && !d.preview && !d.spotify
  timer=Timer.scheduledTimer(withTimeInterval:0.055,repeats:true){[weak self] _ in
   guard let self else{return}
   ticks+=1
   if #available(macOS 14.2,*), !d.preview && ticks%40==0 {self.queue.async{self.connect(d,next)}}
   var v=level()
   if verify && !reported && v>0.00001 {
    print("PASS live YouTube audio",d.browser,v);fflush(stdout);reported=true
   }
   if let p=self.preview,p.isPlaying{p.updateMeters();v=pow(10,p.averagePower(forChannel:0)/20)}
   let y=CGFloat(min(1,log10(1+v*22)/1.05))
   if y>0 || self.bars.contains(where:{$0>0}) {self.bars=Array(self.bars.dropFirst())+[y]}
  }
 }
}
struct Waves:View{
 @ObservedObject var meter:Meter
 let colors:[Color]
 var body:some View{
  HStack(spacing:1.5){ForEach(0..<7,id:\.self){i in Capsule().frame(width:2,height:2+18*meter.bars[i])}}.foregroundStyle(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing)).frame(height:22).animation(.linear(duration:0.055),value:meter.bars)
 }
}
// Average three vertical bands in sRGB, weighting saturated pixels over shadows.
func artworkColors(_ image:NSImage)->[Color] {
 let side=24
 var rgba=[UInt8](repeating:0,count:side*side*4)
 guard let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return [.white,.gray]}
 rgba.withUnsafeMutableBytes{ data in
  if let ctx=CGContext(data:data.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue){
   ctx.interpolationQuality = .medium
   ctx.draw(cg,in:CGRect(x:0,y:0,width:side,height:side))
  }
 }
 return (0..<3).map{band in
  var r=0.0,g=0.0,b=0.0,total=0.0
  for x in band*8..<(band+1)*8 {for y in 0..<side{
   let i=4*(y*side+x)
   let a=Double(rgba[i]),c=Double(rgba[i+1]),d=Double(rgba[i+2])
   let hi=max(a,c,d),lo=min(a,c,d)
   if hi<24 || rgba[i+3]<120 {continue}
   let weight=1+(hi-lo)*(hi-lo)/450
   r+=a*weight;g+=c*weight;b+=d*weight;total+=weight
  }}
  if total==0{return Color(white:0.76)}
  let base=NSColor(srgbRed:r/total/255,green:g/total/255,blue:b/total/255,alpha:1)
  let sat=base.saturationComponent
  return Color(hue:base.hueComponent,saturation:min(0.78,sat*1.35),brightness:min(1,max(0.79,base.brightnessComponent)+Double(band)*0.065))
 }
}
struct Cover:View{
 let d:Display
 @Binding var palette:[Color]
 @State private var image:NSImage?
 var body:some View{
  ZStack{
   if d.preview {Image(nsImage:NSApp.applicationIconImage).resizable()}
   else if let image {Image(nsImage:image).resizable().scaledToFill()}
   else {Color.white.opacity(0.13);Image(systemName:d.spotify ? "music.note":"play.fill").foregroundStyle(d.color)}
  }.frame(width:d.spotify ? 30:42,height:30).clipShape(RoundedRectangle(cornerRadius:5)).task(id:d.art){
   image=nil;palette=[.white,.gray]
   if d.preview{palette=artworkColors(NSApp.applicationIconImage);return}
   guard let u=URL(string:d.art),u.scheme=="https",let host=u.host,["i.scdn.co","i.ytimg.com","img.youtube.com","i1.sndcdn.com","lh3.googleusercontent.com","yt3.ggpht.com"].contains(host) else{return}
   if let (bytes,_)=try? await URLSession.shared.data(from:u),!Task.isCancelled,bytes.count<8_000_000{image=NSImage(data:bytes);if let image {palette=artworkColors(image)
    if CommandLine.arguments.contains("--verify-youtube") && !d.spotify {print("PASS YouTube artwork decoded");fflush(stdout)}
   }}
  }
 }
}
