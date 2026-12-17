import AppKit
import SwiftUI

struct VisibilityRules {
    var hidePlayer=false
    var hideAlerts=false
    var hideAtSource=false

    func hidesMedia(fullScreen:Bool, spotify:Bool, appleMusic:Bool=false, app:String, browser:String, youtubeActive:Bool)->Bool {
        if fullScreen && hidePlayer {return true}
        guard hideAtSource else{return false}
        if appleMusic {return app==musicID}
        if spotify {return app==spotifyID}
        return !browser.isEmpty && app==browser && youtubeActive
    }

    // Only inspect window geometry. Native full-screen windows on a notched
    // display can start below the camera housing instead of at y=0.
    static func fullScreen(on screen:NSScreen, front:NSRunningApplication)->Bool {
        guard let primary=NSScreen.screens.first else{return false}
        let frame=screen.frame
        let top=primary.frame.maxY-frame.maxY
        let safe=screen.safeAreaInsets.top
        let options=NSApp.currentSystemPresentationOptions
        let native=options.contains(.fullScreen)
        if native && NSScreen.screens.count==1 {return true}
        let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        for w in windows {
            guard w[kCGWindowOwnerPID as String] as? Int32 == front.processIdentifier,
                  w[kCGWindowLayer as String] as? Int == 0,
                  let rect=w[kCGWindowBounds as String] as? [String:CGFloat],
                  let x=rect["X"],let y=rect["Y"],let width=rect["Width"],let height=rect["Height"] else{continue}
            if abs(x-frame.minX)<2 && abs(width-frame.width)<2 && abs(y+height-top-frame.height)<2 &&
                (abs(y-top)<2 || (safe>0 && abs(y-top-safe)<2)) {return true}
        }
        return false
    }
}
struct VisibilityButton:View {
    @ObservedObject var model:Model
    @State private var shown=false
    var body:some View {
        Button {shown.toggle()} label:{Label("Visibility",systemImage:"eye")}.controlSize(.large)
        .popover(isPresented:$shown,arrowEdge:.bottom){
            VStack(alignment:.leading,spacing:15){
                Toggle("Give priority to Claude",isOn:$model.preferClaude)
                Text("Show Claude’s working status ahead of Now Playing. Alerts always appear first.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                Text("Full screen").font(.headline)
                Toggle("Hide Now Playing in full screen",isOn:$model.hidePlayer)
                Toggle("Hide notifications in full screen",isOn:$model.hideAlerts)
                Text("Alert sounds still play.").font(.caption).foregroundStyle(.secondary).padding(.top,-9)
                Divider()
                Text("While watching or listening").font(.headline)
                Toggle("Hide Now Playing in YouTube, Spotify or Music",isOn:$model.hideSource)
                Text("Switch to another tab or app to see the player again.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.toggleStyle(.switch).tint(accent).padding(20).frame(width:380)
        }
    }
}
