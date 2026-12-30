import SwiftUI

struct Options: View {
    let page: Sheet
    @EnvironmentObject private var studio: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var digits = ""
    @FocusState private var enteringBPM: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if page == .rhythm {
                    Picker("节拍设置", selection: $tab) {
                        Text("拍号").tag(0)
                        Text("节奏").tag(1)
                        Text("训练").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 18).padding(.bottom, 8)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 17) {
                        switch page {
                        case .tuning: tuning
                        case .tempo: tempo
                        case .rhythm:
                            switch tab {
                            case 0: MeterOptions()
                            case 1: PulseOptions()
                            default: TrainingOptions()
                            }
                        case .help: guide
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                }
                .id(tab)
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
            }
            .foregroundStyle(Ink.text)
            .background(Ink.surface)
            .navigationTitle(page.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(page == .tempo ? "取消" : "完成") { dismiss() }
                }
            }
        }
        .presentationDetents(page == .tempo ? [.height(240)] : page == .tuning ? [.fraction(0.78), .large] : [.large])
    }

    @ViewBuilder private var tuning: some View {
        let t = studio.tuning
        OptionGroup("律制") {
            Choices(Temperament.allCases.map(\.rawValue), selected: t.temperament.rawValue, columns: 3) { i in
                studio.tuning.temperament = Temperament.allCases[i]
            }
        }
        if t.temperament == .just {
            OptionGroup("调式") {
                Choices(["大调", "自然小调"], selected: t.minor ? "自然小调" : "大调", columns: 2) {
                    studio.tuning.minor = $0 == 1
                }
            }
        }
        if t.temperament != .equal {
            OptionGroup("主音") {
                Choices(Tuning.keys, selected: t.key, columns: 6) { studio.tuning.key = Tuning.keys[$0] }
            }
        }
        OptionGroup("基准音  A4 = 442 Hz") {
            switch t.temperament {
            case .equal:
                Hint("每个八度均分为十二个半音，适合与固定音高的乐器合奏。")
            case .fifths:
                Hint("从主音按纯五度推算。调小提琴空弦时选 A，核对 G3、D4、A4 和 E5。")
            case .just:
                Hint("调性和调式会改变各音的目标频率。换调时，A4 始终为 442 Hz。")
            }
            Hint("双音中的每个音跟随所选律制，两音之间的音程始终与纯律比较。")
        }
    }

    private var tempo: some View {
        let value = Int(digits) ?? 0
        let valid = (20...400).contains(value)
        func applyTempo() {
            guard valid else { return }
            studio.setTempo(value)
            dismiss()
        }
        return VStack(spacing: 16) {
            HStack {
                TextField("20～400", text: $digits)
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .keyboardType(.numberPad).focused($enteringBPM)
                    .submitLabel(.done)
                    .onSubmit(applyTempo)
                    .accessibilityLabel("起始速度")
                    .onChange(of: digits) { _, new in digits = String(new.filter(\.isNumber).prefix(3)) }
                    .onAppear { enteringBPM = true }
                Text("BPM").font(.headline).foregroundStyle(Ink.sub)
            }.padding(.horizontal, 15).padding(.vertical, 12)
                .background(Ink.paper, in: RoundedRectangle(cornerRadius: 15))
            Button("设置速度", action: applyTempo)
                .buttonStyle(Pill(style: .primary, wide: true)).disabled(!valid)
        }
    }

    @ViewBuilder private var guide: some View {
        HStack {
            Brand()
            VStack(alignment: .leading, spacing: 3) {
                Text("律拍  \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.headline)
                Text("开发者  Kyle/林俊烨").font(.subheadline).foregroundStyle(Ink.green)
            }
        }
        OptionGroup("开始调音") {
            Hint("每次启动默认选「单音」。点「开启调音」并允许使用麦克风，保持一个长音。指针偏左时升高音高，偏右时降低音高。点左上方的律制名称换调。A4 固定为 442 Hz。")
        }
        OptionGroup("练习双音") {
            Hint("在调音面板下方选「双音」，随时可以切回「单音」。「双刻度」分别显示两个音的偏差。「音程表盘」按纯律比较两音距离，偏宽时收窄，偏窄时拉开。三全音同时列出增四度和减五度。")
            Hint("八度的泛音容易重合，有时只能识别一个音。先保持低音，再加入高音，尽量减少揉弦。")
        }
        OptionGroup("节拍和训练") {
            Hint("点速度数字输入 20～400 BPM，或连续点「测速」。点拍格可循环切换强、次强、弱和静音。在设置中调整拍号、重音分组、计速单位和节奏细分。")
            Hint("例如练 6/8 拍，选 3+3 分组、附点四分音符和 60 BPM，再选「只打组首」，每小节会听到间隔一秒的两声。暂停保留训练进度，方形停止键重置本轮。")
        }
        OptionGroup("同时使用与锁屏") {
            Hint("外放拍点影响音准时，试试耳机或调低节拍音量。切到后台或锁屏后，调音会自动关闭。已启动的节拍器可通过系统媒体控件操作。通话或拔出耳机导致暂停后，请手动继续。")
        }
        OptionGroup("隐私") {
            Hint("声音仅在本机实时分析，不保存、不上传。节拍器可单独使用，无需麦克风权限。")
        }
    }
}

struct OptionGroup<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Ink.sub)
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
}

struct Choices: View {
    let labels: [String]
    let selected: String
    let columns: Int
    let action: (Int) -> Void
    init(_ labels: [String], selected: String, columns: Int, action: @escaping (Int) -> Void) {
        self.labels = labels
        self.selected = selected
        self.columns = columns
        self.action = action
    }
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
            ForEach(labels.indices, id: \.self) { i in
                let on = labels[i] == selected
                Button {
                    action(i)
                } label: {
                    Text(labels[i]).font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.76)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? Ink.onGreen : Ink.text)
                        .background(on ? Ink.green : Ink.paper, in: RoundedRectangle(cornerRadius: 13))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
