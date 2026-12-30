import SwiftUI

struct BeatPanel: View {
    let height: CGFloat
    let scale: CGFloat
    @Binding var sheet: Sheet?
    @EnvironmentObject private var studio: Studio
    @State private var tapID = 0
    private var r: Rhythm { studio.rhythm }
    private var silent: Bool { r.gaps && studio.tick?.silent == true }
    private var hidden: Bool { silent && r.hide }
    private var stopped: Bool { studio.playback == .stopped }
    private var small: Bool { height < 310 }
    private var label: String { studio.playing ? "暂停节拍" : stopped ? "开始节拍" : "继续节拍" }
    private func s(_ value: CGFloat) -> CGFloat { value * scale }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: s(6)) {
                Button {
                    sheet = .rhythm
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "waveform").foregroundStyle(Ink.green)
                        Text("节拍器").font(.system(size: s(17), weight: .bold))
                        HStack(spacing: 3) {
                            Text(r.meter).font(.system(size: s(15), weight: .bold))
                            Image(systemName: "chevron.down").font(.system(size: s(12)))
                        }.foregroundStyle(Ink.green)
                    }
                    .frame(maxWidth: .infinity, minHeight: s(44), alignment: .leading).contentShape(Rectangle())
                }
                Button {
                    sheet = .rhythm
                } label: {
                    Label("设置", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(Pill(style: .plain, scale: scale)).accessibilityLabel("节拍与训练设置")
            }
            Spacer(minLength: s(small ? 0 : 4))
            speed
            Spacer(minLength: 0)
            Slider(
                value: Binding(get: { Double(r.bpm) }, set: { studio.setTempo(Int($0.rounded())) }),
                in: 20...400, step: 1
            )
            .frame(height: s(small ? 35 : 42)).accessibilityLabel("起始速度").accessibilityValue("\(r.bpm) BPM")
            Spacer(minLength: s(3))
            beats
            Spacer(minLength: s(2))
            Text(detail).font(.system(size: s(small ? 11 : 12), weight: .medium))
                .foregroundStyle(silent ? Ink.gold : Ink.sub)
                .frame(maxWidth: .infinity, minHeight: s(small ? 20 : 26))
            Spacer(minLength: s(2))
            controls
        }
        .lineLimit(1).minimumScaleFactor(0.72)
        .panel(height: height, scale: scale)
    }

    private var speed: some View {
        HStack(spacing: s(8)) {
            Button {
                sheet = .tempo
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(String(studio.tempo))
                            .font(.system(size: s(small ? 38 : height > 420 ? 63 : 48), weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("BPM").font(.system(size: s(13), weight: .semibold)).foregroundStyle(Ink.sub)
                    }
                    Text(r.label(r.unit) + " / 拍").font(.system(size: s(12))).foregroundStyle(Ink.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityLabel("起始速度 \(r.bpm)，当前 \(studio.tempo) BPM")
            .accessibilityHint("输入起始速度").accessibilityIdentifier("tempo")
            adjust(-1)
            adjust(1)
        }
    }

    private func adjust(_ delta: Int) -> some View {
        Button {
            studio.setTempo(r.bpm + delta)
        } label: {
            Image(systemName: delta < 0 ? "minus" : "plus").font(.system(size: s(17), weight: .medium))
        }
        .buttonStyle(Pill(style: .plain, scale: scale))
        .buttonRepeatBehavior(.enabled)
        .disabled(!(20...400).contains(r.bpm + delta))
        .accessibilityLabel(delta < 0 ? "速度减一" : "速度加一")
    }

    private var beats: some View {
        GeometryReader { geometry in
            let size = max(6, min(12, Int(geometry.size.width / 39)))
            let beat = min(studio.tick?.position.beat ?? 0, r.count - 1)
            let start = hidden || stopped ? 0 : (beat / size) * size
            HStack(spacing: s(5)) {
                ForEach(start..<min(start + size, r.count), id: \.self) { i in
                    let active = studio.playing && !hidden && beat == i
                    let level = r.split == .group && !r.isGroupStart(i) ? 0 : r.accents[i]
                    Button {
                        studio.rhythm.flip(i)
                    } label: {
                        VStack(spacing: 2) {
                            Text(level == 0 ? "×" : "\(i+1)").font(
                                .system(size: s(16), weight: active || level > 1 ? .bold : .medium))
                            HStack(spacing: s(2)) {
                                ForEach(0..<level, id: \.self) { _ in Circle().frame(width: s(3), height: s(3)) }
                            }.frame(height: s(4))
                        }
                        .foregroundStyle(active ? Ink.onGreen : level > 1 ? Ink.green : Ink.sub)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            active ? Ink.green : level > 1 ? Ink.tint : Ink.paper,
                            in: RoundedRectangle(cornerRadius: s(12), style: .continuous)
                        )
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("第 \(i+1) 拍，\(Rhythm.levels[level])")
                    .accessibilityHint("切换重音")
                }
            }
        }.frame(height: s(height > 420 ? 58 : 44))
    }

    private var detail: String {
        if hidden { return "静音练习中" }
        var pieces = [String]()
        if let tick = studio.tick, !stopped { pieces.append("第 \(tick.position.bar+1) 小节") }
        if r.gaps { pieces.append(silent ? "静音" : "响 \(r.onBars) / 静 \(r.offBars)") }
        if r.ramp { pieces.append("提速至 \(max(r.bpm, r.target))") } else { pieces.append(r.split.rawValue) }
        if !r.ramp && !r.gaps {
            pieces.append(r.timbre.rawValue)
            if stopped { pieces.append(r.count > 8 ? "设置中编辑全部拍格" : "点拍格改重音") }
        }
        if r.volume == 0 { pieces.append("仅视觉") }
        return pieces.joined(separator: "  ·  ")
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                studio.tap()
                tapID += 1
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "hand.tap")
                    Text(tapID > 0 ? "再点" : "测速")
                }
            }
            .buttonStyle(Pill(scale: scale)).accessibilityLabel("点击测速")
            .task(id: tapID) {
                if tapID > 0 {
                    try? await Task.sleep(for: .seconds(3.2))
                    if !Task.isCancelled { tapID = 0 }
                }
            }
            if !stopped {
                Button(action: studio.stop) { Image(systemName: "stop.fill") }
                    .buttonStyle(Pill(style: .plain, scale: scale)).accessibilityLabel("停止节拍")
            }
            Button {
                studio.playing ? studio.pause() : studio.play()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: studio.playing ? "pause.fill" : "play.fill").font(.system(size: s(14)))
                    Text(label)
                }
            }
            .buttonStyle(Pill(style: .primary, wide: true, height: small ? 46 : 51, scale: scale))
            .accessibilityLabel(label)
        }
    }
}
