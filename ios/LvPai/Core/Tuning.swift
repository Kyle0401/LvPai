import Foundation

enum Temperament: String, CaseIterable, Codable {
    case equal = "十二平均律", fifths = "五度相生律", just = "纯律"
}

struct Sound: Equatable {
    var low = 0.0
    var high = 0.0
    var level = 0.0
}

struct Pitch: Equatable {
    let note: String
    let midi: Int
    let frequency: Double
    let target: Double
    var deviation: Double { cents(frequency / target) }
}

struct IntervalReading: Equatable {
    let name: String
    let ratio: String
    let deviation: Double
}

func cents(_ ratio: Double) -> Double { 1200 * log2(ratio) }

func decimal(_ x: Double, _ places: Int = 1) -> String {
    String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), places, x)
}

func deviationText(_ value: Double, interval: Bool = false) -> String {
    let direction: String
    if abs(value) < 0.05 {
        direction = "准确"
    } else if interval {
        direction = value < 0 ? "偏窄" : "偏宽"
    } else {
        direction = value < 0 ? "偏低" : "偏高"
    }
    return "\(direction) \(decimal(abs(value))) 音分"
}

struct Tuning: Codable, Equatable {
    var temperament = Temperament.equal
    var key = "A"
    var minor = false
    static let keys = [
        "C", "C♯", "D♭", "D", "D♯", "E♭", "E", "F", "F♯", "G♭", "G", "G♯", "A♭", "A", "A♯", "B♭", "B", "C♭",
    ]
    var isMinor: Bool { temperament == .just && minor }
    var title: String {
        guard temperament != .equal else { return temperament.rawValue }
        return temperament.rawValue + " · " + key + (temperament == .just ? (minor ? " 小调" : " 大调") : "")
    }
}

/// Recompute spelling and cent offsets only when the musician changes the tuning.
struct Scale {
    private let offsets: [Double]
    private let names: [String]
    private static func mod12(_ x: Int) -> Int { (x % 12 + 12) % 12 }
    private static let major: [Double] = [
        1, 25 / 24, 9 / 8, 6 / 5, 5 / 4, 4 / 3, 25 / 18, 1.5, 25 / 16, 5 / 3, 9 / 5, 15 / 8,
    ]
    private static let naturalMinor: [Double] = [
        1, 27 / 25, 9 / 8, 6 / 5, 5 / 4, 4 / 3, 36 / 25, 1.5, 8 / 5, 5 / 3, 9 / 5, 15 / 8,
    ]

    init(_ tuning: Tuning = Tuning()) {
        let key = tuning.key
        let letters = Array("CDEFGAB")
        let natural = [0, 2, 4, 5, 7, 9, 11]
        let first = letters.firstIndex(of: key.first ?? "A") ?? 5
        let root = Self.mod12(natural[first] + (key.contains("♯") ? 1 : key.contains("♭") ? -1 : 0))
        let ratios = tuning.isMinor ? Self.naturalMinor : Self.major
        offsets = (0..<12).map { index -> Double in
            let n = Self.mod12(index - root)
            switch tuning.temperament {
            case .equal: return 0
            case .fifths:
                let step = Self.mod12(7 * n + 5) - 5
                return Double(step) * (cents(1.5) - 700)
            case .just: return cents(ratios[n]) - Double(100 * n)
            }
        }
        let useFlats =
            tuning.temperament != .equal
            && (key.contains("♭") || key == "F" || (tuning.isMinor && ["C", "G", "D"].contains(key)))
        var spelling =
            useFlats
            ? ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
            : ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        if tuning.temperament != .equal {
            let diatonic = tuning.isMinor ? [0, 2, 3, 5, 7, 8, 10] : natural
            for i in 0..<7 {
                let letter = (first + i) % 7
                let pc = (root + diatonic[i]) % 12
                let alter = Self.mod12(pc - natural[letter] + 6) - 6
                spelling[pc] = String(letters[letter]) + String(repeating: alter < 0 ? "♭" : "♯", count: abs(alter))
            }
        }
        names = spelling
    }

    func hz(_ midi: Int) -> Double {
        // Anchor the transposed scale at A4, including in non-A keys.
        let distance = Double(midi - 69) * 100 + offsets[Self.mod12(midi)] - offsets[9]
        return 442 * exp2(distance / 1200)
    }

    func noteName(_ midi: Int) -> String {
        let name = names[Self.mod12(midi)]
        let alter = name.filter { $0 == "♯" }.count - name.filter { $0 == "♭" }.count
        return name + String(Int(floor(Double(midi - alter) / 12)) - 1)
    }

    func pitch(_ frequency: Double, previous: Int? = nil) -> Pitch? {
        guard frequency.isFinite, frequency >= 1, frequency <= 24000 else { return nil }
        let m = Int((69 + 12 * log2(frequency / 442)).rounded())
        func error(_ note: Int) -> Double { abs(cents(frequency / hz(note))) }
        var best = (m - 2...m + 2).min { error($0) < error($1) } ?? m
        if let previous, error(previous) < error(best) + 3 { best = previous }
        return Pitch(note: noteName(best), midi: best, frequency: frequency, target: hz(best))
    }

    static func intervals(_ a: Double, _ b: Double) -> [IntervalReading] {
        guard a > 0, b > 0, a.isFinite, b.isFinite else { return [] }
        let ratio = max(a, b) / min(a, b)
        guard ratio <= 24000 else { return [] }
        let steps = Int((12 * log2(ratio)).rounded())
        let octaves = steps / 12, i = steps % 12
        let tops = [1, 16, 9, 6, 5, 4, 45, 3, 8, 5, 16, 15]
        let bottoms = [1, 15, 8, 5, 4, 3, 32, 2, 5, 3, 9, 8]
        let simple = ["同度", "小二度", "大二度", "小三度", "大三度", "纯四度", "增四度", "纯五度", "小六度", "大六度", "小七度", "大七度"]
        let compound = ["纯八度", "小九度", "大九度", "小十度", "大十度", "纯十一度", "增十一度", "纯十二度", "小十三度", "大十三度", "小十四度", "大十四度"]
        func reading(_ n: Int, _ d: Int, alternate: Bool = false) -> IntervalReading {
            var top = n << octaves, bottom = d
            while top % 2 == 0 && bottom % 2 == 0 { top /= 2; bottom /= 2 }
            let base = alternate ? "减五度" : simple[i]
            let name: String
            switch octaves {
            case 0: name = base
            case 1: name = alternate ? "减十二度" : compound[i]
            default: name = "\(octaves)个八度" + (i == 0 ? "" : "＋" + base)
            }
            return IntervalReading(
                name: name, ratio: "\(top)∶\(bottom)",
                deviation: cents(ratio * Double(bottom) / Double(top)))
        }
        let main = reading(tops[i], bottoms[i])
        return i == 6 ? [main, reading(64, 45, alternate: true)] : [main]
    }
}
