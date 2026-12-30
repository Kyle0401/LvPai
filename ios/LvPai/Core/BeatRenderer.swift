import Foundation

struct BeatPosition: Equatable {
    var bar = 0
    var beat = 0
    var part = 0
}

struct Tick: Equatable {
    let sample: Int
    let position: BeatPosition
    let tempo: Int
    let level: Int
    let silent: Bool
}

struct Timeline {
    let rate: Int
    private(set) var cursor = BeatPosition()
    private var clock = 0.0
    var nextSample: Int { Int(clock.rounded()) }

    init(rate: Int) { self.rate = rate }

    mutating func next(_ r: Rhythm) -> Tick {
        if cursor.beat >= r.count { cursor.beat = 0; cursor.part = 0 }
        if cursor.part >= r.split.count { cursor.part = 0 }
        let bpm = r.tempo(at: cursor.bar)
        let silent = r.isSilent(cursor.bar)
        let accent = r.accents[cursor.beat]
        let muted = silent || accent == 0 || (r.split == .group && !r.isGroupStart(cursor.beat))
        let level = muted ? 0 : (cursor.part == 0 ? accent : 4)
        let tick = Tick(sample: nextSample, position: cursor, tempo: bpm, level: level, silent: silent)

        // Preserve fractional samples across events. Rounding each step would accumulate drift.
        clock += Double(rate * 60) / Double(bpm * r.unit) * r.split.length(cursor.part)
        cursor.part += 1
        if cursor.part == r.split.count {
            cursor.part = 0
            cursor.beat += 1
            if cursor.beat == r.count { cursor.beat = 0; cursor.bar += 1 }
        }
        return tick
    }
}

/// Precompute 27 ms percussive transients before starting the hardware.
private struct ClickBank {
    let sounds: [[[Float]]]
    init(rate: Int) {
        sounds = Timbre.allCases.map { voice in
            (0...4).map { level in
                let hz = [0.0, 900, 1200, 1560, 2200][level]
                let gain = [0.0, 0.46, 0.63, 0.87, 0.27][level]
                var seed = UInt32(157 + voice.index * 13 + level)
                var click = [Float](repeating: 0, count: rate * 27 / 1000)
                for i in click.indices {
                    let t = Double(i) / Double(rate)
                    let phase = 2 * Double.pi * hz * t
                    let wave: Double
                    switch voice {
                    case .wood:
                        let fundamental = sin(phase * (1 + 0.085 * exp(-t * 420)))
                        wave = (0.73 * fundamental + 0.27 * sin(phase * 1.73)) * exp(-t * 212)
                    case .digital:
                        wave = (0.8 * sin(phase) + 0.2 * sin(2 * phase)) * exp(-t * 180)
                    case .mechanical:
                        seed = seed &* 1664525 &+ 1013904223
                        let noise = Double(seed) / Double(UInt32.max) * 2 - 1
                        let body = 0.38 * sin(phase * 1.58) + 0.1 * sin(phase * 3.1)
                        wave = (0.52 * noise + body) * exp(-335 * t)
                    }
                    click[i] = Float(wave * gain * min(1, t * 3800) * min(1, (0.027 - t) * 1600))
                }
                return click
            }
        }
    }
}

/// Owned by one audio render thread. Mixing carries tails across arbitrary buffer boundaries.
final class BeatRenderer {
    private var timeline: Timeline
    private let bank: ClickBank
    private var frame = 0
    private var ring = [Float](repeating: 0, count: 4096)
    private(set) var current: Tick?
    private var lastClick = -48000
    var nearClick: Bool { frame - lastClick <= timeline.rate * 175 / 1000 }

    init(rate: Int) {
        precondition(rate == 44100 || rate == 48000)
        timeline = Timeline(rate: rate)
        bank = ClickBank(rate: rate)
    }

    func render(_ buffer: UnsafeMutableBufferPointer<Float>, rhythm: Rhythm) {
        var offset = 0
        while offset < buffer.count {
            if frame >= timeline.nextSample {
                let tick = timeline.next(rhythm)
                if tick.position.part == 0 { current = tick }
                if tick.level > 0 && rhythm.volume > 0 {
                    lastClick = frame
                    let click = bank.sounds[rhythm.timbre.index][tick.level]
                    let gain = Float(rhythm.volume) * 0.01
                    for k in click.indices { ring[(frame + k) & 4095] += gain * click[k] }
                }
            }
            let end = min(buffer.count, offset + timeline.nextSample - frame)
            while offset < end {
                let i = frame & 4095
                buffer[offset] = max(-1, min(1, ring[i]))
                ring[i] = 0
                frame += 1
                offset += 1
            }
        }
    }
}
