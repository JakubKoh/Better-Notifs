import AppKit
import SwiftUI

struct Companion: NSViewRepresentable {
    let name: String
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.imageScaling = .scaleProportionallyUpOrDown
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateNSView(_ view: NSImageView, context: Context) {
        let key=name+(reduceMotion ? "-still":"")
        if view.identifier?.rawValue != key {
            view.identifier = NSUserInterfaceItemIdentifier(key)
            if let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "Animations") {
                if reduceMotion && name.hasSuffix("Failed"),
                   let source=CGImageSourceCreateWithURL(url as CFURL,nil),
                   let last=CGImageSourceCreateImageAtIndex(source,CGImageSourceGetCount(source)-1,nil) {
                    view.image=NSImage(cgImage:last,size:.zero)
                } else {view.image = NSImage(contentsOf: url)}
            }
        }
        view.animates = !reduceMotion
    }
}
struct WorkingDots: View {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/24, paused: reduceMotion)) { tick in
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    let phase = tick.date.timeIntervalSinceReferenceDate * 5.7 - Double(i)*0.82
                    let lift = reduceMotion ? 0.6 : max(0, sin(phase))
                    Circle().fill(tangerine).frame(width: 4, height: 4)
                        .opacity(0.45 + 0.55 * lift).offset(y: -3 * lift)
                }
            }.frame(height: 12)
        }
    }
}

// Read only a bounded tail of recently changed local rollouts. Keep file metadata
// and activity booleans in memory. Never copy prompts or responses into the inbox.
final class CodexActivity {
    private var cache = [URL: (Date, Bool)]()
    private let root: URL
    init(root: URL? = nil) {
        let dir = ProcessInfo.processInfo.environment["CODEX_HOME"].map{URL(fileURLWithPath:$0)} ?? home.appendingPathComponent(".codex")
        self.root = root ?? dir.appendingPathComponent("sessions")
    }
    static func status(_ data: Data, previous: Bool) -> Bool {
        for line in data.split(separator: 10).reversed() {
            let prefix = String(decoding: line.prefix(360), as: UTF8.self)
            guard prefix.contains("\"type\":\"event_msg\"") else {continue}
            if prefix.contains("\"type\":\"task_started\"") {return true}
            if ["task_complete","turn_aborted","task_failed","turn_complete"].contains(where:{prefix.contains("\"type\":\""+$0+"\"")}) {return false}
        }
        return previous
    }
    func scan() -> Bool {
        let now=Date()
        let fmt=DateFormatter()
        fmt.locale=Locale(identifier:"en_US_POSIX")
        fmt.dateFormat="yyyy/MM/dd"
        var next = [URL:(Date,Bool)]()
        for day in [now,now.addingTimeInterval(-86400)] {
            let folder=root.appendingPathComponent(fmt.string(from:day))
            let files=(try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey,.isRegularFileKey])) ?? []
            for f in files where f.pathExtension=="jsonl" && f.lastPathComponent.hasPrefix("rollout-") {
                guard let info=try? f.resourceValues(forKeys:[.contentModificationDateKey,.isRegularFileKey]),info.isRegularFile==true,let date=info.contentModificationDate,now.timeIntervalSince(date)<900 else{continue}
                if let old=cache[f],old.0==date {next[f]=old;continue}
                guard let handle=try? FileHandle(forReadingFrom:f) else{continue}
                defer{try? handle.close()}
                guard let end=try? handle.seekToEnd() else{continue}
                let limit:UInt64=cache[f]==nil ? 4194304:524288
                try? handle.seek(toOffset:end>limit ? end-limit:0)
                if let bytes=try? handle.read(upToCount:Int(limit)){
                    next[f]=(date,Self.status(bytes,previous:cache[f]?.1 ?? false))
                }
            }
        }
        cache=next
        return next.values.contains{$0.1}
    }
}

// Claude Code emits StopFailure only after retries are exhausted. Read a
// bounded tail for a hooked turn or a live CLI session recovering on launch.
enum ClaudeRetry {
    case retry, failed, normal
    static func status(_ data:Data,since:Date)->ClaudeRetry {
        let dates=ISO8601DateFormatter()
        dates.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        var digest:String?
        for line in data.split(separator:10).reversed() {
            guard let item=try? JSONSerialization.jsonObject(with:Data(line)) as? Dict,
                  item["isSidechain"] as? Bool != true,
                  let stamp=item["timestamp"] as? String,let time=dates.date(from:stamp),time>=since else{continue}
            switch item["type"] as? String {
            case "api-request":
                // Interactive Claude can buffer api_error until the turn ends.
                // A repeated main-thread request with no intervening response
                // is a retry, never proof that the turn has failed.
                guard item["querySource"] as? String=="repl_main_thread",
                      let current=item["requestDigest"] as? String,!current.isEmpty else{continue}
                if let digest {return digest==current ? .retry:.normal}
                digest=current
            case "system":
                if item["subtype"] as? String=="api_error",item["retryAttempt"] is Int {return .retry}
            case "assistant":
                return digest==nil && item["isApiErrorMessage"] as? Bool==true ? .failed:.normal
            case "user":return .normal
            default:continue
            }
        }
        return .normal
    }

    // A queued prompt may already be the newest record by the next poll.
    // Report the earlier failure separately so it cannot clear the new turn.
    static func recentFailure(_ data:Data,since:Date)->Date? {
        let marker=Data("\"isApiErrorMessage\"".utf8)
        guard data.range(of:marker) != nil else{return nil}
        let dates=ISO8601DateFormatter()
        dates.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        for line in data.split(separator:10).reversed() where line.range(of:marker) != nil {
            if let item=try? JSONSerialization.jsonObject(with:Data(line)) as? Dict,
               item["type"] as? String=="assistant",item["isSidechain"] as? Bool != true,
               item["isApiErrorMessage"] as? Bool==true,let s=item["timestamp"] as? String,
               let date=dates.date(from:s),date>=since {return date}
        }
        return nil
    }
    static func activeCLI()->[String:Date] {
        let folder=home.appendingPathComponent(".claude/sessions")
        var turns=[String:Date]()
        for url in (try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? [] where url.pathExtension=="json" {
            guard let pid=Int32(url.deletingPathExtension().lastPathComponent),pid>0,kill(pid,0)==0,
                  let data=try? Data(contentsOf:url),let info=try? JSONSerialization.jsonObject(with:data) as? Dict,
                  info["entrypoint"] as? String=="cli",info["status"] as? String=="busy",
                  let id=UUID(uuidString:info["sessionId"] as? String ?? ""),
                  let ms=info["statusUpdatedAt"] as? Double else{continue}
            let start=Date(timeIntervalSince1970:ms/1000)
            if start.timeIntervalSinceNow > -1800 {turns["code"+id.uuidString.lowercased()]=start}
        }
        return turns
    }
    static func scan(_ turns:[String:Date],since:Date = .distantFuture)->[String:(ClaudeRetry,Date?)] {
        let root=home.appendingPathComponent(".claude/projects")
        guard let dirs=try? fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) else{return [:]}
        var results=[String:(ClaudeRetry,Date?)]()
        for (key,start) in turns {
            let id=String(key.dropFirst(4))
            guard UUID(uuidString:id) != nil else{continue}
            for dir in dirs {
                let url=dir.appendingPathComponent(id+".jsonl")
                guard let info=try? url.resourceValues(forKeys:[.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey]),
                      info.isRegularFile==true,info.isSymbolicLink != true,let date=info.contentModificationDate,date>=start,
                      let file=try? FileHandle(forReadingFrom:url) else{continue}
                defer{try? file.close()}
                guard let end=try? file.seekToEnd() else{continue}
                try? file.seek(toOffset:end>65536 ? end-65536:0)
                if let data=try? file.read(upToCount:65536){results[key]=(status(data,since:start),recentFailure(data,since:since))}
                break
            }
        }
        return results
    }
}
