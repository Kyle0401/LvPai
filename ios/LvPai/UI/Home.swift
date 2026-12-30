import SwiftUI

enum Ink {
    static let paper = pair(0xF2F5F2, 0x0C191A)
    static let surface = pair(0xFFFFFF, 0x142627)
    static let text = pair(0x112F30, 0xECF7F3)
    static let sub = pair(0x506B69, 0xA1BEBB)
    static let line = pair(0xD6E3DF, 0x304B48)
    static let green = pair(0x006E5F, 0x6DE3BF)
    static let onGreen = pair(0xFFFFFF, 0x062E27)
    static let tint = pair(0xE0F2EC, 0x1E403B)
    static let gold = pair(0xA14D19, 0xFFB571)
    static let warm = pair(0xFFEBD6, 0x472F23)
    static func indicator(_ value: Double) -> Color { abs(value) < 3.05 ? green : gold }

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(
            uiColor: UIColor { traits in
                let rgb = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
            })
    }
}

enum Sheet: String, Identifiable {
    case tuning = "律制与调性", tempo = "起始速度", rhythm = "节拍与训练", help = "律拍使用指南"
    var id: Self { self }
}

struct Pill: ButtonStyle {
    enum Style { case primary, soft, plain }
    var style: Style = .soft
    var wide = false
    var height: CGFloat = 44
    var scale: CGFloat = 1
    @Environment(\.isEnabled) var enabled
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: (wide ? 16 : 14) * scale, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.76)
            .padding(.horizontal, 13 * scale)
            .frame(minWidth: 44 * scale, maxWidth: wide ? .infinity : nil, minHeight: height * scale)
            .foregroundStyle(style == .primary ? Ink.onGreen : style == .plain ? Ink.text : Ink.green)
            .background(style == .primary ? Ink.green : style == .plain ? Ink.paper : Ink.tint, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.45)
    }
}

extension View {
    func panel(height: CGFloat, scale: CGFloat = 1) -> some View {
        self.padding(.horizontal, (height < 290 ? 13 : 17) * scale)
            .padding(.vertical, (height < 300 ? 8 : 13) * scale)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Ink.surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
            .shadow(color: .black.opacity(0.025), radius: 9, y: 3)
    }
}

struct Brand: View {
    var body: some View {
        Canvas { context, size in
            let scale = size.width / 80
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -14, y: -15)
            var fork = Path()
            fork.move(to: CGPoint(x: 35, y: 33))
            fork.addLine(to: CGPoint(x: 35, y: 50))
            fork.addCurve(to: CGPoint(x: 73, y: 50), control1: CGPoint(x: 35, y: 75), control2: CGPoint(x: 73, y: 75))
            fork.addLine(to: CGPoint(x: 73, y: 33))
            fork.move(to: CGPoint(x: 54, y: 69))
            fork.addLine(to: CGPoint(x: 54, y: 81))
            context.stroke(fork, with: .color(.white), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            var hand = Path()
            hand.move(to: CGPoint(x: 54, y: 54))
            hand.addLine(to: CGPoint(x: 64, y: 29))
            let orange = Color(red: 1, green: 0.745, blue: 0.447)
            context.stroke(hand, with: .color(orange), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: 49, y: 49, width: 10, height: 10)), with: .color(orange))
        }
        .background(Color(red: 0.027, green: 0.349, blue: 0.31), in: RoundedRectangle(cornerRadius: 11))
        .frame(width: 36, height: 36).accessibilityHidden(true)
    }
}

struct Home: View {
    @EnvironmentObject private var studio: Studio
    @State private var sheet: Sheet?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            let wide = width >= 760 && width > height * 0.92
            let compact = height < 460
            let gap: CGFloat = height < 650 ? 8 : 14
            let baseHeaderHeight: CGFloat = wide ? 56 : 50
            let baseAvailable = max(0, height - (compact ? 0 : baseHeaderHeight + gap) - 2 * gap)
            let panelScale = wide ? min(1.35, max(1, baseAvailable / 760)) : 1
            let headerHeight = compact ? 0 : baseHeaderHeight * panelScale
            let available = max(0, height - headerHeight - (compact ? 0 : gap) - 2 * gap)
            let panelHeight = wide
                ? max(410, available - 44)
                : min(560, max(270, available * 0.49))
            let contentMaxWidth: CGFloat = wide ? min(1800, max(1400, width - 48)) : 720
            ScrollView {
                VStack(spacing: gap) {
                    if !compact { header(scale: panelScale).frame(height: headerHeight) }
                    if wide {
                        HStack(alignment: .top, spacing: gap) {
                            TunerPanel(height: panelHeight, scale: panelScale, sheet: $sheet)
                                .frame(maxWidth: .infinity)
                            BeatPanel(height: panelHeight, scale: panelScale, sheet: $sheet)
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        TunerPanel(height: panelHeight, scale: 1, sheet: $sheet)
                        BeatPanel(height: panelHeight, scale: 1, sheet: $sheet)
                    }
                }
                .frame(maxWidth: contentMaxWidth)
                .padding(.horizontal, width < 360 ? 10 : wide ? 24 : 16)
                .padding(.vertical, gap)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Ink.text)
        .background(Ink.paper.ignoresSafeArea())
        .buttonStyle(.plain)
        .sheet(item: $sheet) { page in
            Options(page: page)
                .environmentObject(studio)
                .presentationDragIndicator(.visible)
        }
        .alert("律拍", isPresented: Binding(get: { studio.alertText != nil }, set: { if !$0 { studio.alertText = nil } }))
        {
            if studio.showSettings {
                Button("打开设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            Button("知道了", role: .cancel) {}
        } message: {
            Text(studio.alertText ?? "")
        }
    }

    private func header(scale: CGFloat = 1) -> some View {
        HStack(spacing: 9 * scale) {
            Brand()
            VStack(alignment: .leading, spacing: 2) {
                Text("律拍").font(.system(size: 21 * scale, weight: .bold))
                Text("开发者  Kyle/林俊烨").font(.system(size: 11 * scale)).foregroundStyle(Ink.sub)
            }
            Spacer(minLength: 3)
            Text(studio.simulated ? "测试信号" : "A4 = 442 Hz")
                .font(.system(size: 13 * scale, weight: .semibold)).foregroundStyle(Ink.sub)
            Button {
                sheet = .help
            } label: {
                Image(systemName: "questionmark.circle").font(.system(size: 21 * scale))
                    .foregroundStyle(Ink.sub).frame(width: 44 * scale, height: 44 * scale).contentShape(Rectangle())
            }.accessibilityLabel("使用指南")
        }.lineLimit(1).minimumScaleFactor(0.75)
    }
}
