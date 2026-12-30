import Foundation
import Testing
@testable import LvPaiCore

@Test func allKeysAndIntervals() {
    var checks = 0
    for system in Temperament.allCases {
        for key in Tuning.keys {
            for minor in [true, false] {
                let a = Scale(Tuning(temperament: system, key: key, minor: minor))
                #expect(a.hz(69) == 442)
                for m in 24...108 {
                    #expect(a.hz(m) < a.hz(m + 1))
                    #expect(a.pitch(a.hz(m))?.midi == m)
                    #expect(abs(a.hz(m + 12) / a.hz(m) - 2) < 1e-10)
                    checks += 1
                }
            }
        }
    }
    #expect(checks == 9180)
    #expect(abs(Scale().hz(73) - 556.885104) < 1e-5)
    #expect(abs(Scale(Tuning(temperament: .fifths)).hz(73) - 559.40625) < 1e-7)
    #expect(Scale(Tuning(temperament: .just)).hz(73) == 552.5)
    #expect(abs(Scale(Tuning(temperament: .just, key: "C")).hz(62) - 298.35) < 1e-6)
    #expect(abs(Scale(Tuning(temperament: .just, key: "D")).hz(62) - 442 * 2 / 3.0) < 1e-6)
    #expect(Scale(Tuning(temperament: .just, key: "G")).noteName(66) == "F♯4")
    #expect(Scale(Tuning(temperament: .just, key: "F")).noteName(58) == "B♭3")
    #expect(abs(Scale.intervals(442, Scale().hz(73))[0].deviation - 13.686286) < 1e-5)
    #expect(Scale.intervals(442, 442 * sqrt(2.0)).count == 2)
    #expect(Scale.intervals(200, 500)[0].ratio == "5∶2")
    #expect(Scale().pitch(.nan) == nil)
    #expect(Scale.intervals(0, 442).isEmpty)
}

private let bow = [1.0, 0.71, 0.41, 0.28, 0.21, 0.26, 0.15, 0.09, 0.04]

private func tone(
    _ rate: Int, _ f: Double, _ gain: Double, _ shape: [Double],
    range: Range<Int>? = nil
) -> [Double] {
    var samples = [Double](repeating: 0, count: rate * 2)
    for (k, amplitude) in shape.enumerated() {
        if f * Double(k + 1) > Double(rate) * 0.48 { break }
        let phase = Double(k + 1) * 2 * .pi * f / Double(rate)
        let shift = Double(k) * 0.47 + f * 0.011
        for i in range ?? samples.indices {
            samples[i] += gain * amplitude * sin(Double(i) * phase + shift)
        }
    }
    return samples
}

private func analyze(_ rate: Int, _ x: [Double], _ y: [Double]? = nil, mode: PitchMode = .single) -> [Sound] {
    let engine = PitchEngine(sampleRate: rate, mode: mode)
    return (0..<100).map { frame in
        let start = frame * engine.hop
        let pcm = (start..<(start + engine.hop)).map { i -> Float in
            let value = x[i] + (y?[i] ?? 0)
            return Float((value * 3300).rounded() / 32768)
        }
        return engine.accept(pcm)
    }
}

private func isAccurate(_ s: Sound, _ a: Double, _ b: Double) -> Bool {
    guard s.low > 0 else { return false }
    if b == 0 { return s.high == 0 && abs(cents(s.low / a)) <= 2 }
    return s.high > 0 && abs(cents(s.low / a)) <= 5 && abs(cents(s.high / b)) <= 5
        && abs(cents((s.high / s.low) / (b / a))) <= 5
}

private func score(_ frames: [Sound], _ a: Double, _ b: Double = 0) -> Int {
    frames[12...86].filter { isAccurate($0, a, b) }.count
}

@Test func screenshotSignal() throws {
    let a = 442 * exp2(-3.0 / 1200)
    let b = 552.5 * exp2(5.0 / 1200)
    let engine = PitchEngine(sampleRate: 48000, mode: .doubleStop)
    var sound = Sound()
    for n in 0..<14 {
        let pcm = (0..<engine.hop).map { i -> Float in
            let t = 2 * Double.pi * Double(n * engine.hop + i) / 48000
            let pair = sin(t * a) + sin(t * b) + 0.35 * sin(t * a * 2) + 0.37 * sin(t * b * 2)
            return Float(7000 * pair / 32768)
        }
        sound = engine.accept(pcm)
    }
    let scale = Scale(Tuning(temperament: .just))
    let lo = try #require(scale.pitch(sound.low))
    let hi = try #require(scale.pitch(sound.high))
    let interval = try #require(Scale.intervals(sound.low, sound.high).first)
    print("A4 \(decimal(lo.deviation)), C♯5 \(decimal(hi.deviation)), \(interval.name) \(decimal(interval.deviation))")
    #expect(lo.note == "A4" && abs(lo.deviation + 3) < 0.05)
    #expect(hi.note == "C♯5" && abs(hi.deviation - 5) < 0.05)
    #expect(interval.ratio == "5∶4" && abs(interval.deviation - 8) < 0.05)
}

@Test func singleAndOvertones() {
    var baseline = 0, extended = 0
    for m in 24...108 {
        let f = Scale().hz(m), rate = m.isMultiple(of: 2) ? 48000 : 44100
        let x = tone(rate, f, 1, m.isMultiple(of: 3) ? [1] : bow)
        let ok = score(analyze(rate, x), f)
        if (36...96).contains(m) { baseline += ok } else { extended += ok }
    }
    let strong = tone(48000, 442, 1, [0.25, 1, 0.35, 0.22, 0.12, 0.04])
    #expect(analyze(48000, strong)[12...86].allSatisfy { $0.high == 0 })
    print("C2–C7 \(baseline)/4575, extended \(extended)/1800")
    #expect(Double(baseline) >= 0.95 * 75 * 61)
}

@Test func singleModeTracksTheDominantVoiceOnly() {
    for rate in [44100, 48000] {
        let low = tone(rate, 442, 0.38, bow)
        let high = tone(rate, 552.5, 1, bow)
        let single = analyze(rate, low, high)
        #expect(single.allSatisfy { $0.high == 0 })
        #expect(score(single, 552.5) >= 70)
        #expect(score(analyze(rate, low, high, mode: .doubleStop), 442, 552.5) >= 70)
    }
}

@Test func concurrentTones() {
    var duo = 0, octaves = 0, missed = 0
    for a in [196.444444, 442.0] {
        let x = tone(48000, a, 1, bow)
        for ratio in [1.2, 1.25, 1.5, 1.6, 5.0 / 3, 2.0] {
            for db in [-6.0, 0, 6] {
                for ct in [-20.0, -10, 0, 10, 20] {
                    let b = a * ratio * exp2(ct / 1200)
                    let y = tone(48000, b, pow(10, db / 20), bow)
                    let frames = analyze(48000, x, y, mode: .doubleStop)
                    let ok = score(frames, a, b)
                    if ratio == 2 {
                        octaves += ok
                        var streak = 0
                        for s in frames {
                            streak = isAccurate(s, a, b) ? streak + 1 : 0
                            if streak == 3 { break }
                        }
                        if streak < 3 { missed += 1 }
                    } else {
                        duo += ok
                        #expect(ok >= 68, "f=\(a), ratio=\(ratio), dB=\(db), cents=\(ct)")
                    }
                }
            }
        }
    }
    print("Duo \(duo)/11250, simultaneous octave \(octaves)/2250, no stable reading \(missed)/30")
    #expect(missed <= 2)
    #expect(octaves >= 2085)
}

@Test func delayedOctaveAndRelease() {
    let x = tone(48000, 442, 1, bow)
    let y = tone(48000, 884, 1, bow, range: 24000..<72000)
    let samples = analyze(48000, x, y, mode: .doubleStop)
    #expect(samples.prefix(22).allSatisfy { $0.high == 0 })
    #expect(samples[38...68].filter { $0.high > 0 }.count >= 28)
    #expect(samples.suffix(10).allSatisfy { $0.high == 0 })
}

@Test func uncorrelatedInputs() {
    let p = PitchEngine(sampleRate: 48000)
    var seed: UInt32 = 442, falsePitches = 0
    for _ in 0..<100 {
        let noise = (0..<p.hop).map { _ -> Float in
            seed = seed &* 1664525 &+ 1013904223
            return Float(Int(seed % 1701) - 850) / 32768
        }
        if p.accept(noise).low > 0 { falsePitches += 1 }
    }
    #expect(falsePitches <= 3)
    for _ in 0..<10 { #expect(p.accept([Float](repeating: 0, count: p.hop)).low == 0) }
}

@Test func mixedTimbres() {
    var total = 0
    for key in [48, 55, 60, 62, 69, 76] {
        let a = Scale().hz(key)
        let x = tone(44100, a, 0.9, [0.63, 1, 0.51, 0.36, 0.46, 0.11, 0.09, 0.18, 0.03])
        for interval in [3, 4, 7, 8, 9] {
            let b = Scale().hz(key + interval)
            let y = tone(44100, b, 0.7, [1, 0.1, 0.043])
            total += score(analyze(44100, x, y, mode: .doubleStop), a, b)
        }
    }
    print("Mixed \(total)/2250")
    #expect(total >= 2025)
}
