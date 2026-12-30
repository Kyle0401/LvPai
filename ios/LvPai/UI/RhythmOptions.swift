import SwiftUI

struct MeterOptions: View {
    @EnvironmentObject private var studio: Studio
    @State private var grouping = ""
    @FocusState private var editing: Bool
    private var r: Rhythm { studio.rhythm }
    private var parts: [Int]? { Rhythm.parse(grouping, count: r.count) }
    private var suggestions: [String] {
        switch r.count {
        case 4: ["2+2", "4"]
        case 5: ["2+3", "3+2"]
        case 6: ["3+3", "2+2+2"]
        case 7: ["2+2+3", "2+3+2", "3+2+2"]
        default: []
        }
    }

    var body: some View {
        OptionGroup("常用拍号") {
            Choices(Rhythm.presets.map { "\($0.0)/\($0.1)" }, selected: r.meter, columns: 4) { i in
                let (n, d) = Rhythm.presets[i]
                select(n, d)
            }
        }
        OptionGroup("自定义拍号  ·  " + r.meter) {
            Stepper(
                "每小节音符数  \(r.count)", value: Binding(get: { r.count }, set: { select($0, r.denominator) }), in: 1...32)
            Hint("拍号分母")
            Choices(Rhythm.denominators.map(String.init), selected: String(r.denominator), columns: 6) { i in
                select(r.count, Rhythm.denominators[i])
            }
        }
        OptionGroup("重音分组") {
            HStack {
                TextField("合计 \(r.count) 拍", text: $grouping)
                    .keyboardType(.numbersAndPunctuation).focused($editing).submitLabel(.done)
                    .onSubmit { if parts != nil { apply(grouping) } }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(Ink.paper, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("重音分组")
                Button("应用") { apply(grouping) }
                    .buttonStyle(Pill(style: .primary)).disabled(parts == nil)
            }
            if parts == nil {
                Text("请用 + 分隔正整数，合计 \(r.count) 拍。").font(.footnote).foregroundStyle(Ink.gold)
            }
            if !suggestions.isEmpty {
                Choices(suggestions, selected: r.grouping, columns: suggestions.count) { apply(suggestions[$0]) }
            }
            Hint("每组的第一拍设为重音。应用分组会重置逐拍强弱，可在「节奏」中继续调整。")
        }.onAppear { grouping = r.grouping }
    }

    private func select(_ n: Int, _ d: Int) {
        studio.rhythm.setMeter(n, d)
        grouping = studio.rhythm.grouping
        editing = false
    }

    private func apply(_ raw: String) {
        guard let values = Rhythm.parse(raw, count: r.count) else { return }
        studio.rhythm.regroup(values)
        grouping = studio.rhythm.grouping
        editing = false
    }
}

struct PulseOptions: View {
    @EnvironmentObject private var studio: Studio
    private var r: Rhythm { studio.rhythm }

    var body: some View {
        OptionGroup("计速单位  ·  \(r.bpm) BPM") {
            let units = r.denominator == 1 ? [1] : [1, 2, 3]
            Choices(units.map(r.label), selected: r.label(r.unit), columns: units.count) {
                studio.rhythm.unit = units[$0]
            }
            Hint("每次点击测速代表一个计速单位。按起始速度，每小节约 \(decimal(r.duration, 2)) 秒。")
        }
        OptionGroup("逐拍重音  ·  " + r.grouping) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(r.accents.indices, id: \.self) { i in
                    let level = r.accents[i]
                    Button {
                        studio.rhythm.flip(i)
                    } label: {
                        Text("\(i+1)  \(Rhythm.levels[level])")
                            .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.68)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(level == 3 ? Ink.onGreen : level == 2 ? Ink.green : Ink.sub)
                            .background(
                                level == 3 ? Ink.green : level == 2 ? Ink.tint : Ink.paper,
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("第\(i+1)拍，\(Rhythm.levels[level])")
                }
            }
            Hint("轻点按强、次强、弱、静音循环切换。静音仍保留原时长。")
        }
        OptionGroup("节奏细分") {
            Choices(Subdivision.allCases.map(\.rawValue), selected: r.split.rawValue, columns: 3) {
                studio.rhythm.split = Subdivision.allCases[$0]
            }
            Hint(r.split == .group ? "每组只在第一拍发声，其余拍格继续计时。" : "按拍号分母细分。附点的第二声落在每格的 3/4 处，反附点落在 1/4 处。")
        }
        OptionGroup("音色") {
            Choices(Timbre.allCases.map(\.rawValue), selected: r.timbre.rawValue, columns: 3) {
                studio.rhythm.timbre = Timbre.allCases[$0]
            }
        }
        OptionGroup(r.volume == 0 ? "音量  ·  仅视觉提示" : "音量  ·  \(r.volume)%") {
            Slider(
                value: Binding(get: { Double(r.volume) }, set: { studio.rhythm.volume = Int($0.rounded()) }),
                in: 0...100, step: 1
            )
            .accessibilityLabel("节拍音量")
        }
    }
}

struct TrainingOptions: View {
    @EnvironmentObject private var studio: Studio
    private var r: Rhythm { studio.rhythm }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Toggle("渐进提速", isOn: $studio.rhythm.ramp).font(.headline)
            if r.ramp {
                Stepper("每隔 \(r.every) 小节", value: $studio.rhythm.every, in: 1...99)
                Stepper("增加 \(r.increment) BPM", value: $studio.rhythm.increment, in: 1...40)
                let goal = max(r.target, r.bpm)
                Stepper(
                    "目标 \(goal) BPM", value: Binding(get: { goal }, set: { studio.rhythm.target = $0 }), in: r.bpm...400
                )
                Slider(
                    value: Binding(
                        get: { Double(goal) }, set: { studio.rhythm.target = max(r.bpm, Int($0.rounded())) }),
                    in: 20...400, step: 1
                )
                .accessibilityLabel("目标速度")
                Hint("从 \(r.bpm) BPM 开始，每 \(r.every) 小节加 \(r.increment) BPM，达到 \(goal) BPM 后保持。")
            } else {
                Hint("按固定小节数提高速度，逐步练到目标速度。")
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 13) {
            Toggle("静音训练", isOn: $studio.rhythm.gaps).font(.headline)
            if r.gaps {
                Stepper("发声 \(r.onBars) 小节", value: $studio.rhythm.onBars, in: 1...99)
                Stepper("静音 \(r.offBars) 小节", value: $studio.rhythm.offBars, in: 1...99)
                Toggle("静音时隐藏拍点", isOn: $studio.rhythm.hide)
                Hint("每响 \(r.onBars) 小节，静音 \(r.offBars) 小节。静音期间计时和提速继续。")
            } else {
                Hint("节拍器按整小节静音，恢复时检验自己的节奏。")
            }
        }
        Divider()
        Hint("暂停会保留训练进度。按方形停止键回到第一小节和起始速度。")
    }
}
