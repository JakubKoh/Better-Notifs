import Foundation
import Accelerate

// The Core Audio callback only copies mono samples. It never waits for the UI.
final class AudioWindow {
    private let lock = NSLock()
    private var ring = [Float](repeating: 0, count: 16384)
    private var end = 0, available = 0
    private var rate = 0.0
    func push(_ data: UnsafePointer<Float>, count: Int, sampleRate: Double) {
        guard count > 0, lock.try() else { return }
        defer { lock.unlock() }
        if rate != sampleRate { rate = sampleRate; end = 0; available = 0 }
        let n = min(count, ring.count), first = min(n, ring.count - end)
        let src = data.advanced(by: count - n)
        ring.withUnsafeMutableBufferPointer { buf in
            let dst = buf.baseAddress!
            dst.advanced(by: end).update(from: src, count: first)
            if first < n { dst.update(from: src.advanced(by: first), count: n - first) }
        }
        end = (end + n) % ring.count
        available = min(available + n, ring.count)
    }

    // Consume on the display clock. If a device stops delivering buffers,
    // feed silence rather than leaving the last frame stuck on screen.
    func take(into buffer: inout [Float]) -> (Int,Double) {
        lock.lock()
        defer { lock.unlock() }
        let n = min(available, buffer.count)
        if n > 0 {
            let start = (end - n + ring.count) % ring.count
            let first = min(n, ring.count - start)
            ring.withUnsafeBufferPointer { src in
                buffer.withUnsafeMutableBufferPointer { dst in
                    dst.baseAddress!.update(from: src.baseAddress!.advanced(by:start),count:first)
                    if first < n {dst.baseAddress!.advanced(by:first).update(from:src.baseAddress!,count:n-first)}
                }
            }
        }
        available = 0
        return (n,rate)
    }
}

// Seven simultaneous frequency bands, using the same 50 ms Hann window
// and frequency boundaries as the trailer. All processing is local.
final class Spectrum {
    private let count: Int
    let sampleRate: Double
    private let plan: vDSP_DFT_Setup
    private let bins: [Range<Int>]
    private let window: [Float], zeros: [Float]
    private var history: [Float], input: [Float], real: [Float], imag: [Float]
    private var peaks = [Float](repeating:0,count:7)
    private var bars = [CGFloat](repeating:0,count:7)
    private var missingBlocks = 0
    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        let n = Int((sampleRate * 0.05).rounded())
        count = n
        var size = 1
        while size < n { size *= 2 }
        plan = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(size), .FORWARD)!
        let edges = [40,100,200,400,800,1600,3100,7000].map {
            min(size/2, Int((Double($0)*Double(size)/sampleRate).rounded()))
        }
        bins = zip(edges,edges.dropFirst()).map { $0..<$1 }
        window = (0..<n).map { Float(0.5 - 0.5*cos(2 * Double.pi * Double($0)/Double(n-1))) }
        history = Array(repeating:0,count:n)
        zeros = Array(repeating:0,count:size)
        input = zeros; real = zeros; imag = zeros
    }
    deinit { vDSP_DFT_DestroySetup(plan) }

    func update(_ samples: UnsafeBufferPointer<Float>) -> [CGFloat] {
        let n = min(count,samples.count)
        if n == 0 {
            missingBlocks += 1
            if missingBlocks < 3 { return bars }
            if missingBlocks == 3 { history.withUnsafeMutableBufferPointer { $0.update(repeating:0) } }
            return smooth(Array(repeating:0,count:7))
        }
        missingBlocks = 0
        history.withUnsafeMutableBufferPointer { h in
            let p = h.baseAddress!
            if n < count { memmove(p,p.advanced(by:n),(count-n)*MemoryLayout<Float>.size) }
            p.advanced(by:count-n).update(from:samples.baseAddress!.advanced(by:samples.count-n),count:n)
        }
        vDSP_vmul(history,1,window,1,&input,1,vDSP_Length(count))
        vDSP_DFT_Execute(plan,input,zeros,&real,&imag)
        let values = bins.map { range -> Float in
            var power: Float = 0
            for k in range { power += real[k]*real[k] + imag[k]*imag[k] }
            let rms = sqrt(power/Float(max(1,range.count))) / Float(count)
            return rms.isFinite ? rms : 0
        }
        return smooth(values)
    }
    private func smooth(_ values: [Float]) -> [CGFloat] {
        for i in bars.indices {
            // A recent peak per band keeps quiet treble readable without
            // flattening transients. The floor prevents noise pumping.
            peaks[i] = max(values[i],peaks[i]*0.994)
            let v = max(0,values[i]-0.000012)
            let target = CGFloat(min(1,v / max(0.00028,peaks[i]*0.98)))
            bars[i] += (target-bars[i]) * (target > bars[i] ? 0.59 : 0.39)
            if bars[i] < 0.006 { bars[i] = 0 }
        }
        return bars
    }
}
