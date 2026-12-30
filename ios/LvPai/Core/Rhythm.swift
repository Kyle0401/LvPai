import Foundation

enum Subdivision: String, CaseIterable, Codable {
    case group = "只打组首", basic = "原拍", two = "二等分", three = "三连音"
    case four = "四等分", dotted = "附点", reverse = "反附点"

    var count: Int {
        switch self {
        case .group, .basic: 1
        case .two, .dotted, .reverse: 2
        case .three: 3
        case .four: 4
        }
    }

    func length(_ part: Int) -> Double {
        switch self {
        case .dotted: part == 0 ? 0.75 : 0.25
        case .reverse: part == 0 ? 0.25 : 0.75
        default: 1 / Double(count)
        }
    }
}

enum Timbre: String, CaseIterable, Codable {
    case wood = "木鱼", digital = "电子音", mechanical = "机械"
    var index: Int {
        switch self {
        case .wood: 0;
        case .digital: 1;
        case .mechanical: 2
        }
    }
}

struct Rhythm: Codable, Equatable {
    var bpm = 80
    var denominator = 4
    var unit = 1
    var groups = [2, 2]
    var accents = [3, 1, 2, 1]
    var split = Subdivision.basic
    var timbre = Timbre.wood
    var volume = 70
    var ramp = false
    var every = 8, increment = 4, target = 120
    var gaps = false
    var onBars = 4, offBars = 4
    var hide = false

    static let denominators = [1, 2, 4, 8, 16, 32]
    static let presets = [
        (2, 4), (3, 4), (4, 4), (3, 8), (5, 8), (6, 8), (7, 8), (9, 8), (12, 8), (2, 2), (5, 4), (7, 4),
    ]
    static let levels = ["静音", "弱", "次强", "强"]
    var count: Int { accents.count }
    var meter: String { "\(count)/\(denominator)" }
    var grouping: String { groups.map(String.init).joined(separator: "+") }
    var duration: Double { Double(count * 60) / Double(bpm * unit) }
    var isValid: Bool {
        (20...400).contains(bpm) && (1...32).contains(count) && Self.denominators.contains(denominator)
            && (1...3).contains(unit) && (denominator != 1 || unit == 1) && groups.count <= count
            && groups.allSatisfy { (1...32).contains($0) } && groups.reduce(0, +) == count
            && accents.allSatisfy { (0...3).contains($0) } && (0...100).contains(volume) && (1...99).contains(every)
            && (1...40).contains(increment) && (20...400).contains(target) && (1...99).contains(onBars)
            && (1...99).contains(offBars)
    }

    func label(_ value: Int) -> String {
        let name = [1: "全", 2: "二分", 4: "四分", 8: "八分", 16: "十六分", 32: "三十二分"]
        return (value == 3 ? "附点" : "") + (name[value == 1 ? denominator : denominator / 2] ?? "二全") + "音符"
    }
    func tempo(at bar: Int) -> Int {
        ramp ? min(max(bpm, target), bpm + bar / every * increment) : bpm
    }
    func isSilent(_ bar: Int) -> Bool { gaps && bar % (onBars + offBars) >= onBars }
    func isGroupStart(_ beat: Int) -> Bool {
        var start = 0
        for group in groups {
            if start == beat { return true }
            start += group
        }
        return false
    }

    static func parse(_ raw: String, count: Int) -> [Int]? {
        guard (1...32).contains(count), raw.count <= 128 else { return nil }
        var values = [Int]()
        for part in raw.replacingOccurrences(of: "＋", with: "+").components(separatedBy: "+") {
            guard let n = Int(part.trimmingCharacters(in: .whitespaces)), (1...32).contains(n) else { return nil }
            values.append(n)
        }
        return values.reduce(0, +) == count ? values : nil
    }

    mutating func regroup(_ parts: [Int]) {
        guard parts.count <= 32, parts.allSatisfy({ (1...32).contains($0) }),
            (1...32).contains(parts.reduce(0, +))
        else { return }
        groups = parts
        accents = parts.enumerated().flatMap { i, n in
            [i == 0 ? 3 : 2] + Array(repeating: 1, count: n - 1)
        }
    }

    mutating func setMeter(_ n: Int, _ d: Int) {
        guard (1...32).contains(n), Self.denominators.contains(d) else { return }
        let compound = d == 8 && n >= 6 && n.isMultiple(of: 3)
        if compound {
            regroup(Array(repeating: 3, count: n / 3))
        } else {
            regroup([4: [2, 2], 5: [2, 3], 7: [2, 2, 3]][n] ?? [n])
        }
        denominator = d
        unit = compound ? 3 : 1
        split = .basic
    }

    mutating func flip(_ beat: Int) {
        if accents.indices.contains(beat) { accents[beat] = (accents[beat] + 3) % 4 }
    }
}

struct Tapper {
    private var last: TimeInterval?
    private var gaps: [TimeInterval] = []
    mutating func tap(_ time: TimeInterval) -> Int? {
        guard let prior = last, time > prior, time - prior <= 3.1 else {
            gaps.removeAll(); last = time
            return nil
        }
        let gap = time - prior
        guard gap >= 0.115 else { return nil }
        if !gaps.isEmpty {
            let mean = gaps.reduce(0, +) / Double(gaps.count)
            if abs(mean - gap) > 0.4 * mean { gaps.removeAll() }
        }
        if gaps.count == 7 { gaps.removeFirst() }
        gaps.append(gap)
        last = time
        return max(20, min(400, Int((60 * Double(gaps.count) / gaps.reduce(0, +)).rounded())))
    }
}
