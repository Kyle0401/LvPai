import Foundation

enum PitchMode: Sendable {
    case single, doubleStop
}

/// 20 ms hops. A stream is confined to the analysis queue; no audio is saved.
final class PitchEngine {
    let hop: Int
    let mode: PitchMode
    private let rate: Double
    private let coefficients: [Double] = (0...40).map { j in
        let x = Double(j - 20)
        let sinc = j == 20 ? 0.204 : sin(0.204 * .pi * x) / (.pi * x)
        return sinc * (0.54 - 0.46 * cos(2 * .pi * Double(j) / 40))
    }
    private var delay = [Double](repeating: 0, count: 64)
    private var index = 0
    private var recent = [Double](repeating: 0, count: 2048)
    private var stored = 0
    private let fft = Spectrum()
    private var previous = Sound(), older = Sound()
    private var lastLow = 0.0
    private let octave = OctaveEvidence()

    init(sampleRate: Int, mode: PitchMode = .single) {
        precondition(sampleRate == 48000 || sampleRate == 44100)
        self.mode = mode
        hop = sampleRate / 50
        rate = Double(sampleRate) / 4
    }

    func accept(_ pcm: [Float], nearClick: Bool = false) -> Sound {
        precondition(pcm.count == hop)
        let total = (pcm.count + (index & 3)) / 4
        let end = recent.count
        for i in total..<end { recent[i - total] = recent[i] }
        var offset = end - total
        for sample in pcm {
            delay[index & 63] = sample.isFinite ? Double(sample) : 0
            index += 1
            if index & 3 == 0 {
                var value = 0.0
                for k in coefficients.indices { value += coefficients[k] * delay[(index - 1 - k) & 63] }
                recent[offset] = value
                offset += 1
            }
        }
        stored = min(end, stored + total)
        guard Double(stored) >= 0.076 * rate else { return Sound() }
        let n = min(stored, Int((rate * 0.12).rounded()))
        let start = end - n
        let mean = recent[start...].reduce(0, +) / Double(n)
        var power = 0.0, loudest = 0.0, quietest = Double.infinity, tail = 0.0
        for block in 0..<8 {
            var energy = 0.0
            for i in (start + block * n / 8)..<(start + (block + 1) * n / 8) {
                let v = recent[i] - mean
                energy += v * v
            }
            quietest = min(quietest, energy)
            loudest = max(loudest, energy)
            power += energy
            if block >= 6 { tail += energy }
        }
        let rms = sqrt(power / Double(n))
        // Reject impulses without muting a sustained note at every metronome tick.
        if rms < 0.00031 || power < loudest * (nearClick ? 1.85 : 1.35)
            || (nearClick && quietest < loudest * 0.0005 && power < loudest * 3) || tail < power * 0.0004
        {
            return filter(Sound(level: rms))
        }
        let peaks = fft.peaks(recent, start: start, mean: mean, rate: rate)
        guard let strongest = peaks.first,
            strongest.mag >= rms * Double(n) * (nearClick ? 0.086 : 0.081)
        else {
            return filter(Sound(level: rms))
        }
        return filter(pick(peaks, yin: yinPitch(start, n), rms: rms, nearClick: nearClick))
    }

    /// Cumulative mean normalized difference. A YIN match alone cannot create a note.
    private func yinPitch(_ start: Int, _ n: Int) -> Double {
        let limit = min(Int(rate / 30), n / 2 - 1)
        var sum = 0.0, last = 0.0, prior = 0.0
        for lag in 1...limit {
            var d = 0.0, i = start
            while i < start + n - limit {
                let a = recent[i] - recent[i + lag]
                d += a * a
                i += 2
            }
            sum += d
            let value = d * Double(lag) / (sum + 1e-20)
            if lag >= 4 && last < 0.145 && last <= value && last < prior {
                let correction = 0.5 * (prior - value) / (value + prior - 2 * last + 1e-15)
                return rate / (Double(lag - 1) + correction)
            }
            prior = last
            last = value
        }
        return 0
    }

    private func harmonic(_ hz: Double, _ base: Double) -> Int {
        guard base > 0 else { return 0 }
        let h = (hz / base).rounded()
        guard (1...48).contains(h) && abs(hz - base * h) < max(3.6, hz * 0.0076) else { return 0 }
        return Int(h)
    }

    private func pick(_ peaks: [Partial], yin: Double, rms: Double, nearClick: Bool) -> Sound {
        let ref = peaks[0].mag
        var first = 0.0, best = 0.0
        for p in peaks where (30...4350).contains(p.f) && p.mag >= ref * 0.065 {
            var score = p.mag
            for q in peaks {
                let h = harmonic(q.f, p.f)
                if h >= 2 { score += q.mag * 0.93 / sqrt(Double(h) * 0.5) }
            }
            if yin > 0 && abs(yin / p.f - 1) < 0.025 { score += ref * 0.5 }
            if score > best { first = p.f; best = score }
        }
        guard first > 0 else { return Sound(level: rms) }
        // Prefer a visible fundamental even if the second harmonic is louder.
        for p in peaks where p.mag >= ref * 0.13 && p.f >= 30 {
            if (2...4).contains(harmonic(first, p.f)) && peaks.filter({ harmonic($0.f, p.f) > 0 }).count >= 2 {
                first = p.f
            }
        }
        func refine(_ base: Double, avoiding second: Double = 0) -> Double {
            var weight = 0.0, total = 0.0
            for q in peaks {
                let h = harmonic(q.f, base)
                guard (1...7).contains(h) else { continue }
                let estimate = q.f / Double(h)
                if h > 1 && (harmonic(q.f, second) > 0 || abs(estimate - base) > max(1.1, base * 0.003)) { continue }
                let w = q.mag * (h == 1 ? 2.2 : 1)
                total += w * estimate
                weight += w
            }
            return weight > 0 ? total / weight : base
        }
        // Track the best-supported fundamental, even when it is the higher note.
        // Single mode never searches for a second voice or accumulates octave evidence.
        guard mode == .doubleStop else { return Sound(low: refine(first), level: rms) }
        let low = peaks.min { abs($0.f - first) < abs($1.f - first) }!
        var other = 0.0, strength = 0.0
        for p in peaks {
            guard (30...4350).contains(p.f), harmonic(p.f, first) == 0, harmonic(first, p.f) == 0,
                abs(p.f - first) >= max(19, first * 0.022)
            else { continue }
            var support = 0.0, count = 0
            for q in peaks {
                let h = harmonic(q.f, p.f)
                if h >= 2 && harmonic(q.f, first) == 0 {
                    support += q.mag / sqrt(Double(h))
                    if q.mag > ref * 0.052 { count += 1 }
                }
            }
            let minimum = count >= 2 ? 0.095 : count == 1 ? 0.14 : nearClick ? 0.34 : 0.24
            if p.mag >= ref * minimum && p.mag + support > strength {
                strength = p.mag + support
                other = p.f
            }
        }
        if other > 0 {
            for p in peaks where p.mag > ref * 0.16 && p.f >= 30 && harmonic(p.f, first) == 0 {
                if (2...4).contains(harmonic(other, p.f)) { other = p.f }
            }
        }
        let arriving = previous.high == 0 && abs(previous.low / first - 2) < 0.025 && abs(older.low / first - 2) < 0.025
        let upper = octave.detect(
            peaks, low: low, same: abs(lastLow / first - 1) < 0.022,
            arriving: arriving, nearClick: nearClick)
        lastLow = first
        if upper > 0
            && (other == 0 || abs(other / first - 2) < 0.045
                || (other / first > 3.8 && abs(other / upper - (other / upper).rounded()) < 0.11))
        {
            return Sound(low: first, high: upper, level: rms)
        }
        // Resolve displaced upper partials of slightly mistuned octaves.
        let distance = abs(other / (4 * first) - 1)
        if other > 3.9 * first && distance < 0.016 && distance > 0.006
            && peaks.contains(where: { abs($0.f / (2 * first) - 1) < 0.017 && $0.mag > ref * 0.18 })
        {
            let related: [Double] = peaks.compactMap { p in
                let h = (p.f / other * 2).rounded()
                guard (3...8).contains(h), abs(cents(p.f / (other * h * 0.5))) < 5 else { return nil }
                return p.f / h
            }
            other = related.isEmpty ? 0 : related.reduce(0, +) / Double(related.count)
        }
        let x = refine(first, avoiding: other)
        guard other > 0 else { return Sound(low: x, level: rms) }
        let y = refine(other, avoiding: first)
        return Sound(low: min(x, y), high: max(x, y), level: rms)
    }

    private func filter(_ raw: Sound) -> Sound {
        func stable(_ f: Double) -> Double {
            guard f > 0 else { return 0 }
            func nearest(_ s: Sound) -> Double { abs(s.low - f) < abs(s.high - f) ? s.low : s.high }
            let p = nearest(previous), o = nearest(older)
            if abs(p - f) > f * 0.035 && abs(o - f) > f * 0.035 { return 0 }
            return abs(o - f) < f * 0.01 && abs(p - f) < f * 0.01 ? (o + p * 2 + f * 3) / 6 : f
        }
        let lo = stable(raw.low), hi = stable(raw.high)
        older = previous
        previous = raw
        if raw.low == 0 { lastLow = 0 }
        return lo == 0 ? Sound(low: hi, level: raw.level) : Sound(low: lo, high: hi, level: raw.level)
    }
}

private struct Partial {
    let f: Double
    let mag: Double
}

/// Distinguish a changed even-harmonic spectrum from a single rich tone.
private final class OctaveEvidence {
    private var baseline = [Double](repeating: 0, count: 4)
    private var held = 0, changed = 0
    private var fromAbove = false

    func detect(_ peaks: [Partial], low: Partial, same: Bool, arriving: Bool, nearClick: Bool) -> Double {
        let f = low.f
        if !same { held = 0; changed = 0; fromAbove = arriving }
        guard f <= 2150 else { return 0 }
        let fundamental = peaks.first { abs($0.f / (2 * f) - 1) < 0.034 }
        var estimates: [(hz: Double, h: Int)] = []
        var odd = 0.0, highEven = 0.0, upperCount = 0
        var profile = [Double](repeating: 0, count: 4)
        for p in peaks {
            let h = Int((p.f / f).rounded())
            guard (2...20).contains(h), abs(p.f / (Double(h) * f) - 1) <= 0.016 else { continue }
            if !h.isMultiple(of: 2) {
                if h >= 5 { odd += p.mag }
                continue
            }
            if h <= 8 { profile[h / 2 - 1] = max(profile[h / 2 - 1], p.mag / low.mag) }
            if h >= 4 { estimates.append((p.f / Double(h / 2), h)) }
            if h >= 6 { highEven += p.mag; upperCount += 1 }
        }
        let shifted = estimates.filter { abs(cents($0.hz / (2 * f))) > 3.5 }
        let groups = shifted.map { a in shifted.filter { abs(cents($0.hz / a.hz)) < 3.5 } }
        if let group = groups.max(by: { $0.count < $1.count }), group.count >= 2,
            group.contains(where: { $0.h >= 6 }),
            group.count >= 3 || (fundamental.map { abs(cents($0.f / group[0].hz)) < 15 } ?? false)
        {
            return group.map(\.hz).sorted()[group.count / 2]
        }
        guard let fundamental, abs(fundamental.f / (2 * f) - 1) <= 0.016 else {
            held = 0; changed = 0; fromAbove = false
            return 0
        }
        if held == 0 { baseline = profile }
        let movement = profile.indices.map { abs(profile[$0] - baseline[$0]) }
        let separate = held >= 4 && movement.reduce(0, +) > 0.64 && movement.dropFirst().reduce(0, +) > 0.25
        if separate && !nearClick { changed += 1 } else if !separate { changed = 0 }
        if changed == 0 && !nearClick && held < 5 {
            for i in baseline.indices { baseline[i] = baseline[i] * 0.66 + profile[i] * 0.34 }
        }
        held += 1
        let comb =
            upperCount >= 3 && highEven > max(odd * 2.65, low.mag * 0.69) && profile[1] > 0.31 && profile[0] > 0.26
            && held >= 3
        if fromAbove && profile[0] < 0.30 { fromAbove = false }
        guard comb || changed >= 2 || fromAbove else { return 0 }
        let aligned = estimates.map(\.hz).filter { abs(cents($0 / fundamental.f)) < 6 }.sorted()
        return aligned.count >= 2 ? aligned[aligned.count / 2] : fundamental.f
    }
}

import Accelerate

/// Zero-padded Hann window and three-bin interpolation of the log power spectrum.
private final class Spectrum {
    private static let size = 4096
    private let plan = vDSP_create_fftsetupD(12, FFTRadix(kFFTRadix2))!
    private var real = [Double](repeating: 0, count: size)
    private var imag = [Double](repeating: 0, count: size)
    private var window: [Double] = []

    deinit { vDSP_destroy_fftsetupD(plan) }

    func peaks(_ samples: [Double], start: Int, mean: Double, rate: Double) -> [Partial] {
        let n = samples.count - start
        let size = Self.size
        if window.count != n {
            window = (0..<n).map { 0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(n - 1)) }
        }
        for i in 0..<n { real[i] = (samples[start + i] - mean) * window[i] }
        for i in n..<size { real[i] = 0 }
        vDSP.clear(&imag)
        real.withUnsafeMutableBufferPointer { re in
            imag.withUnsafeMutableBufferPointer { im in
                var split = DSPDoubleSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                vDSP_fft_zipD(plan, &split, 1, 12, FFTDirection(FFT_FORWARD))
            }
        }
        var high = 0.0
        for i in 1..<(size / 2) {
            real[i] = real[i] * real[i] + imag[i] * imag[i]
            if i >= 10 { high = max(high, real[i]) }
        }
        var peaks = [Partial]()
        for i in 9..<(size / 2 - 1) {
            if real[i] < high * 0.0016 || real[i] <= real[i - 1] || real[i] < real[i + 1] { continue }
            let a = log(real[i - 1] + 1e-24), b = log(real[i] + 1e-24), c = log(real[i + 1] + 1e-24)
            let d = 0.5 * (a - c) / (a - 2 * b + c)
            if d.isFinite { peaks.append(Partial(f: (Double(i) + d) * rate / Double(size), mag: sqrt(real[i]))) }
        }
        return Array(peaks.sorted { $0.mag > $1.mag }.prefix(26))
    }
}
