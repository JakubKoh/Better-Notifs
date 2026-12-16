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
        if view.identifier?.rawValue != name {
            view.identifier = NSUserInterfaceItemIdentifier(name)
            if let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "Animations") {
                view.image = NSImage(contentsOf: url)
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
