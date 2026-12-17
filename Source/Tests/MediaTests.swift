import AppKit
import SwiftUI
import AVFoundation

func runMediaTests() {
    // Use the installed Music scripting dictionary, without launching or controlling Music.
    let commands = [AppleMusic.script(art:true), AppleMusic.script(art:false),
                    AppleMusic.command(0,paused:false), AppleMusic.command(1,paused:false),
                    AppleMusic.command(1,paused:true), AppleMusic.command(2,paused:false)]
    for command in commands {
        var err:NSDictionary?
        guard NSAppleScript(source:command)?.compileAndReturnError(&err)==true else {
            fatalError("Music script did not compile: \(String(describing:err))")
        }
    }
    let player=AppleMusic()
    let bytes=Data([1,2,3])
    player.update("First","Artist",paused:false,art:bytes)
    let first=player.track
    precondition(first.controllable && first.isMusic && first.playerID==musicID && !first.spotify)
    let stamp=player.stamp
    player.update("First","Artist",paused:true)
    precondition(player.track.localArt==bytes && player.stamp==stamp)
    let other=Display(kind:1,title:"Older",spotify:true)
    precondition(Display.preferred([(other,.distantPast),(player.track,stamp)])==other)
    player.update("Second","Artist",paused:false)
    precondition(player.track.localArt==nil && player.track.title=="Second")
    precondition(Display.preferred([(other,stamp),(player.track,.distantFuture)])==player.track)
    let rules=VisibilityRules(hideAtSource:true)
    precondition(rules.hidesMedia(fullScreen:false,spotify:false,appleMusic:true,app:musicID,browser:"",youtubeActive:false))
    precondition(!rules.hidesMedia(fullScreen:false,spotify:false,appleMusic:true,app:spotifyID,browser:"",youtubeActive:false))
    player.reset()
    precondition(player.track.kind==0)
    print("PASS Music dictionary, controls, pause/resume, artwork changes, visibility and source arbitration")

    for rate in [44100,48000,96000] {
        let ring=AudioWindow()
        var buffer=[Float](repeating:0,count:16384)
        // Numerical test vectors only. No audio device is opened.
        for (index,hz) in [70,150,300,600,1200,2400,4800].enumerated() {
            let analyzer=Spectrum(sampleRate:Double(rate))
            let block=rate/60
            var values=[CGFloat]()
            for frame in 0..<18 {
                let samples=(0..<block).map { i in Float(0.1*sin(2*Double.pi*Double(hz)*Double(i+frame*block)/Double(rate))) }
                samples.withUnsafeBufferPointer {ring.push($0.baseAddress!,count:block,sampleRate:Double(rate))}
                let (n,sr)=ring.take(into:&buffer)
                precondition(n==block && sr==Double(rate))
                values=buffer.withUnsafeBufferPointer { analyzer.update(UnsafeBufferPointer(rebasing:$0[..<n])) }
            }
            precondition(values.count==7 && values[index]>0.9 && values[index]==values.max()!)
            precondition(values.allSatisfy{(0...1).contains($0)})
            for _ in 0..<24 {values=analyzer.update(UnsafeBufferPointer(start:nil,count:0))}
            precondition(values.allSatisfy{$0==0})
        }
        print("PASS seven independent bands, ring wrap, silence recovery at \(rate) Hz")
    }
    if CommandLine.arguments.count==3 {
        let file=try! AVAudioFile(forReading:URL(fileURLWithPath:CommandLine.arguments[1]))
        let format=file.processingFormat
        let n=AVAudioFrameCount(format.sampleRate/60)
        let pcm=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:n)!
        let analyzer=Spectrum(sampleRate:format.sampleRate)
        var rows=[[CGFloat]]()
        while file.framePosition<file.length {
            try! file.read(into:pcm,frameCount:n)
            let data=pcm.floatChannelData!
            let samples=(0..<Int(pcm.frameLength)).map {i in
                (data[0][i]+data[Int(format.channelCount)-1][i])/2
            }
            rows.append(samples.withUnsafeBufferPointer {analyzer.update($0)})
        }
        try! JSONEncoder().encode(rows).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
        print("PASS analyzed \(rows.count) frames from local media")
    }
}
