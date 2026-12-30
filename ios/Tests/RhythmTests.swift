import Foundation
import Testing
@testable import LvPaiCore

@Test func tenMinuteDrift() {
    var maximum = 0.0
    for rate in [44100, 48000] {
        for speed in [20, 137, 400] {
            let r = Rhythm(bpm: speed, split: .three)
            var line = Timeline(rate: rate)
            for i in 0...(speed * 10 * 3) {
                let error = Double(line.next(r).sample) - Double(i * rate * 60) / Double(speed * 3)
                maximum = max(maximum, abs(error))
            }
        }
    }
    print("10 min max error = \(maximum) samples")
    #expect(maximum <= 0.5001)
}

@Test func groupsAndUnits() {
    func beats(_ r: Rhythm) -> [Int] {
        var t = Timeline(rate: 48000)
        return (0...r.count).map { _ in t.next(r) }.filter { $0.level >= 2 }.map { $0.sample / 48 }
    }
    var r = Rhythm(bpm: 60)
    r.setMeter(6, 8)
    #expect(beats(r) == [0, 1000, 2000])
    r.split = .group
    #expect(beats(r) == [0, 1000, 2000])
    r.bpm = 120
    r.setMeter(5, 8)
    #expect(beats(r) == [0, 1000, 2500])
    r.regroup([3, 2])
    #expect(beats(r) == [0, 1500, 2500])
    #expect(Rhythm.parse("2+2+2", count: 7) == nil)
    #expect(Rhythm.parse("2＋3+2", count: 7) == [2, 3, 2])
    #expect(Rhythm.parse("2++3", count: 5) == nil)
    #expect(Rhythm.parse("33", count: 33) == nil)
    r.bpm = 137
    for n in 1...32 {
        for d in Rhythm.denominators {
            for split in Subdivision.allCases {
                r.setMeter(n, d)
                r.split = split
                var clock = Timeline(rate: 48000)
                for _ in 0..<(n * split.count) { _ = clock.next(r) }
                #expect(clock.cursor.bar == 1)
                #expect(abs(Double(clock.nextSample) - r.duration * 48000) < 0.51)
            }
        }
    }
}

@Test func training() {
    let r = Rhythm(ramp: true, target: 96, gaps: true)
    var time = Timeline(rate: 48000)
    let events = (0..<160).map { _ in time.next(r) }
    for tick in events {
        let bar = tick.position.bar
        #expect(tick.tempo == 80 + 4 * min(4, bar / 8))
        #expect(tick.silent == (bar % 8 >= 4))
        #expect(tick.silent == (tick.level == 0))
    }
    #expect(events[32].tempo == 84)
    #expect(events[128].tempo == 96)
    #expect(events[32].sample == 24 * 48000)
}

@Test func tapTempo() {
    var t = Tapper()
    let result = [5, 5.5, 5.52, 6, 9.9, 12.9, 13.05].map { t.tap($0) }
    #expect(result == [nil, 120, nil, 120, nil, 20, 400])
}

@Test func clickRejectionAndDuo() {
    for v in Timbre.allCases {
        let r = Rhythm(bpm: 137, split: .two, timbre: v)
        let renderer = BeatRenderer(rate: 48000)
        let single = PitchEngine(sampleRate: 48000)
        let duo = PitchEngine(sampleRate: 48000, mode: .doubleStop)
        var data = [Float](repeating: 0, count: single.hop)
        var falseNotes = 0, good = 0
        for j in 0..<250 {
            data.withUnsafeMutableBufferPointer { renderer.render($0, rhythm: r) }
            if single.accept(data, nearClick: renderer.nearClick).low != 0 { falseNotes += 1 }
            for i in data.indices {
                let t = 2 * Double.pi * Double(i + j * single.hop) / 48000
                let signal = 3000 * (sin(442 * t) + sin(663 * t)) / 32768
                data[i] = data[i] * 0.52 + Float(signal)
            }
            let s = duo.accept(data, nearClick: renderer.nearClick)
            if j >= 12 && abs(cents(s.low / 442)) < 5 && abs(cents(s.high / 663)) < 5 { good += 1 }
        }
        print("\(v.rawValue) false \(falseNotes)/250, duo \(good)/238")
        #expect(falseNotes == 0)
        #expect(good >= 215)
    }
}

@Test func renderBufferBoundaries() {
    let first = BeatRenderer(rate: 48000), second = BeatRenderer(rate: 48000)
    let r = Rhythm(bpm: 400, unit: 3, split: .four)
    var whole = [Float](repeating: 0, count: 65536)
    whole.withUnsafeMutableBufferPointer { first.render($0, rhythm: r) }
    var blocks = [Float]()
    for _ in 0..<128 {
        var block = [Float](repeating: 0, count: 512)
        block.withUnsafeMutableBufferPointer { second.render($0, rhythm: r) }
        blocks += block
    }
    #expect(whole == blocks)
    #expect(whole.contains { abs($0) > 0.1 })
    #expect(first.current == second.current)
}

@Test func settingsAndEdits() throws {
    var r = Rhythm(bpm: 81, ramp: true, gaps: true, hide: true)
    r.setMeter(6, 8)
    r.split = .group
    r.flip(3)
    #expect(r.isValid)
    let copy = try JSONDecoder().decode(Rhythm.self, from: JSONEncoder().encode(r))
    #expect(copy == r)
    var timeline = Timeline(rate: 44100)
    for _ in 0..<5 { _ = timeline.next(r) }
    r.setMeter(2, 4)
    #expect(timeline.next(r).position.beat == 0)
    r.accents = [1, 4]
    #expect(!r.isValid)
    r.groups = [Int.max, 1]
    #expect(!r.isValid)
}
