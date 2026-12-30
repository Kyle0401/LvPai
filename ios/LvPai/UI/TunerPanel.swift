import SwiftUI

struct TunerPanel: View {
    let height: CGFloat
    let scale: CGFloat
    @Binding var sheet: Sheet?
    @EnvironmentObject private var studio: Studio
    private var short: Bool { height < 320 }
    private var middle: CGFloat { height - (height < 300 ? 104 : 114) }
    private var doubleStop: Bool { studio.pitchMode == .doubleStop }
    private func s(_ value: CGFloat) -> CGFloat { value * scale }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: s(6)) {
                Button {
                    sheet = .tuning
                } label: {
                    HStack(spacing: 5) {
                        Text(studio.tuning.title).font(.system(size: s(17), weight: .bold))
                        Image(systemName: "chevron.down").font(.system(size: s(12), weight: .medium)).foregroundStyle(Ink.sub)
                    }
                    .frame(maxWidth: .infinity, minHeight: s(44), alignment: .leading)
                    .contentShape(Rectangle())
                }.accessibilityHint("选择律制、主音和调式").accessibilityIdentifier("tuning")
                Button(action: studio.toggleMicrophone) {
                    HStack(spacing: 6) {
                        Image(systemName: studio.microphone ? "mic.fill" : "mic")
                        Text(studio.microphone ? "调音中" : "开启调音")
                    }
                }
                .buttonStyle(Pill(style: studio.microphone ? .soft : .primary, scale: scale))
                .disabled(studio.requesting)
                .accessibilityLabel(studio.microphone ? "关闭调音" : "开启调音")
            }
            Group {
                if doubleStop, let low = studio.readings.low, let high = studio.readings.high,
                    !studio.readings.intervals.isEmpty {
                    duo(low, high, studio.readings.intervals)
                } else {
                    single(studio.readings.low)
                }
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity, minHeight: middle)
            HStack(spacing: s(8)) {
                if doubleStop {
                    HStack(spacing: 0) {
                        segment("双刻度", selected: !studio.dial, secondary: true) { studio.dial = false }
                        segment("音程表盘", selected: studio.dial, secondary: true) { studio.dial = true }
                    }
                    .padding(s(3)).background(Ink.paper, in: Capsule())
                    .accessibilityElement(children: .contain).accessibilityLabel("双音视图")
                } else {
                    Text("识别模式").font(.system(size: s(14), weight: .medium)).foregroundStyle(Ink.sub)
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    segment("单音", selected: !doubleStop) { studio.pitchMode = .single }
                    segment("双音", selected: doubleStop) { studio.pitchMode = .doubleStop }
                }
                .padding(s(3)).background(Ink.paper, in: Capsule())
                .accessibilityElement(children: .contain).accessibilityLabel("识别模式")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .panel(height: height, scale: scale)
    }

    private func segment(
        _ name: String, selected: Bool, secondary: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(name).font(.system(size: s(secondary ? 13 : 14), weight: .semibold))
                .foregroundStyle(selected ? (secondary ? Ink.green : Ink.onGreen) : Ink.sub)
                .padding(.horizontal, s(secondary ? 10 : 16)).frame(minWidth: s(44), minHeight: s(38))
                .background(selected ? (secondary ? Ink.tint : Ink.green) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func single(_ note: Pitch?) -> some View {
        VStack(spacing: short ? 3 : 6) {
            ZStack(alignment: .bottom) {
            ArcScale(value: note?.deviation, limit: 50, scale: scale)
                if let note {
                    Text(note.note)
                        .font(.system(size: s(short ? 35 : height > 420 ? 59 : 47), weight: .bold, design: .rounded))
                } else {
                    HStack(spacing: 4) {
                        ForEach(0..<9, id: \.self) { i in
                            let base: [CGFloat] = [9, 15, 21, 12, 27, 17, 12, 19, 8]
                            let level = studio.microphone ? 0.55 + min(1.3, max(0.1, studio.readings.level * 40)) : 1
                            Capsule().fill(studio.microphone ? Ink.green : Ink.line)
                                .frame(width: s(4), height: s(base[i] * level))
                        }
                    }.padding(.bottom, 8).accessibilityHidden(true)
                }
            }.frame(height: min(middle * 0.60, s(220)))
            if let note {
                Text(deviationText(note.deviation)).font(.system(size: s(short ? 18 : 23), weight: .bold))
                    .foregroundStyle(Ink.indicator(note.deviation))
                Text("\(decimal(note.frequency, 2)) Hz   /   目标 \(decimal(note.target, 2)) Hz")
                    .font(.system(size: s(13))).foregroundStyle(Ink.sub)
                if doubleStop {
                    Text("已识别一个音，等待第二个音").font(.system(size: s(12))).foregroundStyle(Ink.sub)
                }
            } else {
                Text(studio.microphone ? "等待琴声" : "调音未开启")
                    .font(.system(size: s(short ? 17 : 20), weight: .semibold))
                Text(doubleStop
                    ? (studio.microphone ? "请同时持续演奏两个音" : "开启后同时识别两个音")
                    : (studio.microphone ? "请持续演奏一个音" : "开启后只识别一个音"))
                    .font(.system(size: s(13))).foregroundStyle(Ink.sub)
            }
        }
    }

    private func duo(_ low: Pitch, _ high: Pitch, _ spans: [IntervalReading]) -> some View {
        VStack(spacing: s(short ? 6 : min(20, middle * 0.052))) {
            if studio.dial {
                if spans.count == 1, let span = spans.first {
                    ZStack(alignment: .bottom) {
                        ArcScale(value: span.deviation, limit: 25, scale: scale)
                        Text("\(span.name)  \(span.ratio)")
                            .font(.system(size: s(short ? 16 : 20), weight: .bold))
                    }.frame(height: min(s(230), middle * 0.46))
                    Text(deviationText(span.deviation, interval: true))
                        .font(.system(size: s(short ? 20 : 25), weight: .bold))
                        .foregroundStyle(Ink.indicator(span.deviation))
                }
                HStack(spacing: s(4)) {
                    compactPitch(low)
                    Divider().frame(height: 28).foregroundStyle(Ink.line)
                    compactPitch(high)
                }
                .padding(.vertical, s(6)).background(Ink.paper, in: RoundedRectangle(cornerRadius: s(13)))
            } else {
                pitchRow(low)
                pitchRow(high)
            }
            if !studio.dial || spans.count > 1 {
                ForEach(spans, id: \.name) { span in
                    HStack {
                        Text("\(span.name)  \(span.ratio)").font(.system(size: s(14), weight: .semibold))
                        Spacer(minLength: 4)
                        Text(deviationText(span.deviation, interval: true))
                            .font(.system(size: s(short ? 14 : 17), weight: .bold))
                    }
                    .padding(.horizontal, s(10)).padding(.vertical, s(short ? 5 : 8))
                    .foregroundStyle(Ink.indicator(span.deviation))
                    .background(
                        abs(span.deviation) < 3.05 ? Ink.tint : Ink.warm, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func compactPitch(_ p: Pitch) -> some View {
        VStack(spacing: s(2)) {
            Text("\(p.note)  \(decimal(p.frequency)) Hz").font(.system(size: s(13), weight: .medium))
            Text(deviationText(p.deviation)).font(.system(size: s(15), weight: .semibold))
                .foregroundStyle(Ink.indicator(p.deviation))
        }.frame(maxWidth: .infinity)
    }

    private func pitchRow(_ p: Pitch) -> some View {
        let color = Ink.indicator(p.deviation)
        return VStack(spacing: short ? 3 : 7) {
            HStack(alignment: .firstTextBaseline, spacing: s(7)) {
                Text(p.note).font(.system(size: s(short ? 22 : height > 480 ? 36 : 29), weight: .bold, design: .rounded))
                Text("\(decimal(p.frequency, 2)) Hz").font(.system(size: s(12))).foregroundStyle(Ink.sub)
                Spacer(minLength: 1)
                Text(deviationText(p.deviation)).font(.system(size: s(short ? 15 : 18), weight: .bold))
                    .foregroundStyle(color)
            }
            Canvas { context, size in
                let w = size.width, h = size.height
                context.fill(
                    Path(roundedRect: CGRect(x: w * 0.47, y: 0, width: w * 0.06, height: h), cornerRadius: 4),
                    with: .color(Ink.tint))
                for i in 0...40 {
                    let x = w * CGFloat(i) / 40
                    let d = h * (i == 20 ? 0.48 : i % 4 == 0 ? 0.35 : 0.17)
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: h / 2 - d))
                    line.addLine(to: CGPoint(x: x, y: h / 2 + d))
                    context.stroke(line, with: .color(i % 4 == 0 ? Ink.sub : Ink.line), lineWidth: 1)
                }
                let x = w * (0.5 + min(50, max(-50, p.deviation)) / 100)
                context.fill(
                    Path(roundedRect: CGRect(x: x - 2, y: 0, width: 4, height: h), cornerRadius: 2), with: .color(color)
                )
            }.padding(.horizontal, s(4)).frame(height: s(short ? 16 : 22)).accessibilityHidden(true)
        }.accessibilityElement(children: .combine)
    }
}

private struct ArcScale: View {
    let value: Double?
    let limit: Double
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width * 0.52, (size.height - 10) * 1.57)
            let origin = CGPoint(x: size.width / 2, y: radius + 9)
            func point(_ degrees: CGFloat, _ r: CGFloat) -> CGPoint {
                let a = degrees * .pi / 180
                return CGPoint(x: origin.x + r * sin(a), y: origin.y - r * cos(a))
            }
            func arc(_ degrees: Double, _ color: Color) {
                var p = Path()
                p.addArc(
                    center: origin, radius: radius, startAngle: .degrees(-90 - degrees),
                    endAngle: .degrees(-90 + degrees), clockwise: false)
                context.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 8 * scale, lineCap: .round))
            }
            arc(60, Ink.line)
            arc(4, Ink.green)
            for i in -20...20 {
                let angle = CGFloat(i * 3)
                let major = i % 5 == 0
                var tick = Path()
                tick.move(to: point(angle, radius - 8))
                tick.addLine(to: point(angle, radius - (major ? 17 : 13)))
                context.stroke(tick, with: .color(major ? Ink.sub : Ink.line), lineWidth: (major ? 1.4 : 1) * scale)
                if i % 10 == 0 && size.height >= 99 {
                    let v = limit * Double(i) / 20.0
                    let label = (v > 0 ? "+" : "") + (v == v.rounded() ? String(Int(v)) : String(v))
                    context.draw(
                        Text(label).font(.system(size: 11 * scale)).foregroundColor(Ink.sub),
                        at: point(angle, radius - 31))
                }
            }
            if let value {
                let angle = min(1, max(-1, value / limit)) * 60
                let color = Ink.indicator(value)
                var needle = Path()
                needle.move(to: point(angle, radius + 6))
                needle.addLine(to: point(angle, radius - 20))
                context.stroke(needle, with: .color(color), style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
                let center = point(angle, radius)
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - 5 * scale, y: center.y - 5 * scale, width: 10 * scale, height: 10 * scale)),
                    with: .color(color))
            }
        }.accessibilityHidden(true)
    }
}
