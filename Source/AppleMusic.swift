import AppKit
import SwiftUI

let musicID = "com.apple.Music"

// Music.app supplies its own cover bytes. No catalog search or account is required.
final class AppleMusic: NSObject, ObservableObject {
    @Published private(set) var allowed = false
    @Published private(set) var denied = false
    @Published private(set) var checking = false
    @Published private(set) var status = "Open Music to connect"
    private(set) var track = Display()
    private(set) var stamp = Date.distantPast
    private var revision = 0
    private var fetching = false
    private var permissionCheck = false
    private var clearAt: Date?
    private var lastCoverAttempt = Date.distantPast
    private let queue = DispatchQueue(label:"local.betternotifs.music",qos:.userInitiated)
    var enabled = true
    var changed: (() -> Void)?
    var error: ((String) -> Void)?
    private var running: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier:musicID).isEmpty
    }

    func start() {
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(event(_:)),
            name:Notification.Name("com.apple.Music.playerInfo"),object:nil,suspensionBehavior:.deliverImmediately)
        check(false)
    }

    func check(_ prompt: Bool) {
        guard !permissionCheck else { return }
        guard running else {
            if allowed || denied || status != "Open Music to connect" {
                allowed=false; denied=false; status="Open Music to connect"
                reset()
            }
            if prompt, let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:musicID) {
                NSWorkspace.shared.openApplication(at:url,configuration:.init()) { _,err in
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.8) {
                        if let err { self.error?(err.localizedDescription) }
                        else if self.running { self.check(true) }
                    }
                }
            }
            return
        }
        permissionCheck=true
        if prompt {checking=true}
        queue.async {
            let target=NSAppleEventDescriptor(bundleIdentifier:musicID)
            let result=AEDeterminePermissionToAutomateTarget(target.aeDesc,typeWildCard,typeWildCard,prompt)
            DispatchQueue.main.async {
                self.permissionCheck=false
                if prompt {self.checking=false}
                let authorized=result==noErr, refused=result == -1743
                if self.allowed != authorized {self.allowed=authorized}
                if self.denied != refused {self.denied=refused}
                let next=authorized ? "Connected" : (refused ? "Allow Music under Automation" : "Allow access to artwork and controls")
                if self.status != next {self.status=next}
                if self.allowed { self.read() }
                else if self.track.kind != 0 { self.reset() }
            }
        }
    }

    func reset() {
        revision+=1;clearAt=nil;track=Display();stamp = .distantPast
    }

    func tick() {
        if let end=clearAt,Date()>=end {reset()}
    }

    func update(_ title:String, _ artist:String, paused:Bool, art:Data?=nil) {
        clearAt=nil
        let same=track.kind==1 && track.title==title && track.detail==artist
        if !same || (track.paused && !paused) {stamp=Date()}
        if !same && art==nil {lastCoverAttempt = .distantPast}
        track=Display(kind:1,title:title,detail:artist,appleMusic:true,
                      localArt:art ?? (same ? track.localArt:nil),paused:paused)
    }

    @objc private func event(_ notification:Notification) {
        DispatchQueue.main.async {
            guard self.enabled, self.allowed else {return}
            self.revision+=1
            if let info=notification.userInfo,let state=info["Player State"] as? String,
               let name=info["Name"] as? String, !name.isEmpty,["Playing","Paused"].contains(state) {
                self.update(name,info["Artist"] as? String ?? "",paused:state=="Paused")
                self.changed?()
            }
            self.read()
        }
    }

    static func script(art:Bool) -> String {
        """
        if application id "com.apple.Music" is not running then return {"stopped"}
        with timeout of 2 seconds
          tell application id "com.apple.Music"
            set playbackState to player state
            if playbackState is stopped then return {"stopped"}
            set bnTrack to current track
            set trackTitle to name of bnTrack
            set performer to ""
            try
              set performer to artist of bnTrack
            end try
            set coverBytes to missing value
            if \(art ? "true" : "false") then
              try
                set coverBytes to raw data of artwork 1 of bnTrack
              end try
            end if
            return {"track", trackTitle, performer, playbackState is paused, coverBytes}
          end tell
        end timeout
        """
    }

    func read() {
        guard allowed,enabled,running,!fetching else {return}
        let rev=revision
        let wantsArt=track.kind==0 || (track.localArt==nil && lastCoverAttempt.timeIntervalSinceNow < -5)
        if wantsArt {lastCoverAttempt=Date()}
        fetching=true
        queue.async {
            var err:NSDictionary?
            let result=NSAppleScript(source:Self.script(art:wantsArt))?.executeAndReturnError(&err)
            let stopped=result?.atIndex(1)?.stringValue=="stopped"
            let title=result?.atIndex(2)?.stringValue
            let artist=result?.atIndex(3)?.stringValue ?? ""
            let paused=result?.atIndex(4)?.booleanValue ?? false
            let data=result?.atIndex(5)?.data
            let artwork=data.flatMap { (16...8_000_000).contains($0.count) ? $0:nil }
            DispatchQueue.main.async {
                self.fetching=false
                guard self.allowed,self.enabled else{return}
                guard rev==self.revision else {self.read();return}
                if let title,!title.isEmpty {
                    let different = self.track.title != title || self.track.detail != artist
                    self.update(title,artist,paused:paused,art:artwork)
                    if different && !wantsArt {self.lastCoverAttempt = .distantPast;self.read()}
                } else if stopped && self.track.kind==1 && self.clearAt==nil {
                    self.clearAt=Date().addingTimeInterval(0.75)
                }
                self.changed?()
            }
        }
    }

    static func command(_ action:UInt8, paused:Bool) -> String {
        let verb=["previous track",paused ? "play":"pause","next track"][Int(action)]
        return "if application id \"com.apple.Music\" is running then tell application id \"com.apple.Music\" to "+verb
    }
    func control(_ action:UInt8) {
        guard action<3,enabled,allowed,running,track.kind==1 else{return}
        revision+=1
        let script=Self.command(action,paused:track.paused)
        queue.async {
            var err:NSDictionary?
            _=NSAppleScript(source:script)?.executeAndReturnError(&err)
            let failed=err != nil
            DispatchQueue.main.asyncAfter(deadline:.now()+0.16) {
                if failed {self.error?("Couldn’t control Music. Check Automation access.")}
                self.read()
            }
        }
    }
}
