import AppKit
let path=CommandLine.arguments[1]
for n in [16,32,128,256,512] {
 for scale in [1,2] {
  let s=n*scale
  let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:s,pixelsHigh:s,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
  NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
  let c=NSGraphicsContext.current!.cgContext
  c.scaleBy(x:CGFloat(s)/1024,y:CGFloat(s)/1024)
  let bg=NSBezierPath(roundedRect:NSRect(x:92,y:92,width:840,height:840),xRadius:192,yRadius:192)
  NSGradient(starting:NSColor(srgbRed:0.11,green:0.36,blue:0.32,alpha:1),ending:NSColor(srgbRed:0.51,green:0.94,blue:0.73,alpha:1))!.draw(in:bg,angle:75)
  bg.addClip()
  let tile=NSBezierPath(roundedRect:NSRect(x:205,y:310,width:614,height:780),xRadius:160,yRadius:160)
  NSColor(white:0.045,alpha:1).setFill();tile.fill()
  let check=NSBezierPath();check.move(to:NSPoint(x:365,y:595));check.line(to:NSPoint(x:466,y:495));check.line(to:NSPoint(x:665,y:702));check.lineCapStyle = .round;check.lineJoinStyle = .round;check.lineWidth=71
  NSColor(srgbRed:0.51,green:0.94,blue:0.73,alpha:1).setStroke();check.stroke()
  try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"/icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png"))
 }
}
