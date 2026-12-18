import SwiftUI
import TimerCore

/// 플로팅 창의 본문. 설정한 모양으로 타이머 하나를 그린다.
/// 1초마다 값이 바뀌므로 1초짜리 선형 애니메이션으로 이어서, 그림이 뚝뚝 끊기지 않고 흘러가듯 줄어든다.
struct TimerVisual: View {
    let presentation: TimerPresentation
    let settings: AppSettings
    let size: CGSize
    let cornerRadius: CGFloat
    /// 특정 시각의 남은 비율. 물결처럼 1초보다 촘촘히 그리는 모양이 쓴다.
    var fractionAt: (Date) -> Double = { _ in 1 }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var style: VisualStyle { settings.visualStyle }
    private var small: Bool { settings.showDigitsWithVisual && style.canShowSmallDigits }
    private var color: Color { presentation.tone.color(settings, tint: presentation.tint) }
    private var strongShadow: Bool { settings.digitsNeedShadow }
    private var h: CGFloat { size.height }
    private var hasLabel: Bool {
        h >= 64 && (presentation.name != nil || presentation.stepLabel != nil || presentation.lapCount > 0)
    }

    var body: some View {
        content
            // 그림만 있을 때도 VoiceOver가 남은 시간을 읽는다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(presentation.accessibilityLabel)
    }

    @ViewBuilder private var content: some View {
        switch style {
        case .digits:
            // 이름·단계 글자가 있으면 그만큼 숫자를 줄여 아래로 내린다.
            digits(size: h * (hasLabel ? 0.7 : VisualLayout.digitsScale))
                .padding(.horizontal, h * VisualLayout.digitsInset)
                .padding(.top, hasLabel ? h * 0.16 : 0)
        case .ring:
            HStack(spacing: h * 0.1) {
                RingShape(fraction: presentation.remainingFraction, lineWidth: max(2, h * 0.065), color: color)
                    .frame(width: h * 0.78, height: h * 0.78)
                if small { digits(size: h * 0.46) }
            }
            .modifier(Blink(on: presentation.blinking))
        case .ringDigits:
            let side = min(size.width, h)
            ZStack {
                RingShape(fraction: presentation.remainingFraction, lineWidth: max(2, side * 0.055), color: color)
                    .frame(width: side * 0.9, height: side * 0.9)
                    .modifier(Blink(on: presentation.blinking))
                digits(size: side * 0.27)
                    .frame(width: side * 0.66)
            }
        case .pie:
            HStack(spacing: h * 0.1) {
                PieShape(fraction: presentation.remainingFraction)
                    .fill(color.opacity(presentation.tone == .idle ? 1 : 0.9))
                    .background(Circle().fill(color.opacity(0.12)))
                    .frame(width: h * 0.78, height: h * 0.78)
                    .animation(presentation.isFast ? nil : .linear(duration: 1), value: presentation.remainingFraction)
                if small { digits(size: h * 0.46) }
            }
            .modifier(Blink(on: presentation.blinking))
        case .bar:
            VStack(spacing: h * 0.08) {
                if small { digits(size: h * 0.44) }
                BarShape(fraction: presentation.remainingFraction, color: color, thickness: max(3, h * 0.08),
                         animated: !presentation.isFast)
                    .frame(width: size.width * 0.8)
            }
            .modifier(Blink(on: presentation.blinking))
        case .water:
            ZStack {
                WaterFill(fractionAt: fractionAt, color: color,
                          animating: presentation.hasSession && !presentation.isPaused && !presentation.isFinished,
                          still: reduceMotion)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .modifier(Blink(on: presentation.blinking))
                if small { digits(size: h * 0.56) }
            }
        }
    }

    /// 글자 크기 설정을 곱한다. 창 높이를 넘지는 않는다.
    private func digits(size: CGFloat) -> some View {
        TimerDigits(presentation: presentation, settings: settings,
                    size: VisualLayout.scaled(size, height: h, settings: settings),
                    onGlass: settings.theme.isGlass, strongShadow: strongShadow, hasGraphic: style != .digits)
    }
}

/// 남은 시간만큼의 고리. 12시에서 시작해 시계 방향으로 줄어든다.
private struct RingShape: View {
    let fraction: Double
    let lineWidth: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: fraction)
        }
        .padding(lineWidth / 2)
    }
}

/// 부엌 타이머처럼 남은 시간만큼의 부채꼴.
private nonisolated struct PieShape: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard fraction > 0 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// 남은 만큼의 막대. 왼쪽부터 채워져 있고 오른쪽부터 줄어든다.
private struct BarShape: View {
    let fraction: Double
    let color: Color
    let thickness: CGFloat
    let animated: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.15))
                Capsule().fill(color)
                    .frame(width: max(thickness, geo.size.width * fraction))
                    .opacity(fraction > 0 ? 1 : 0)
                    .animation(animated ? .linear(duration: 1) : nil, value: fraction)
            }
        }
        .frame(height: thickness)
    }
}

/// 창 안의 물 높이가 남은 시간. 수면에는 천천히 움직이는 물결.
/// 물결은 실행 중일 때만 초당 20번 그리고, 멈춰 있으면 그리지 않는다(배터리).
private struct WaterFill: View {
    let fractionAt: (Date) -> Double
    let color: Color
    let animating: Bool
    /// 손쉬운 사용 "동작 줄이기": 물결 없이 수면만 1초마다 내려간다.
    var still = false

    var body: some View {
        TimelineView(.animation(minimumInterval: still ? 1 : 1 / 20, paused: !animating)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            let level = max(0, min(1, fractionAt(context.date)))
            Canvas { ctx, size in
                let surface = size.height * (1 - level)
                let amplitude = !still && level > 0.001 && level < 0.999 ? min(6, size.height * 0.035) : 0
                ctx.fill(wave(size: size, surface: surface, amplitude: amplitude, phase: t * 1.4, length: 1.0),
                         with: .color(color.opacity(0.14)))
                ctx.fill(wave(size: size, surface: surface, amplitude: amplitude * 0.8, phase: -t * 1.1 + 1.7,
                              length: 1.3),
                         with: .color(color.opacity(0.2)))
            }
        }
        .allowsHitTesting(false)
    }

    private func wave(size: CGSize, surface: CGFloat, amplitude: CGFloat, phase: Double, length: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        let steps = 48
        for i in 0...steps {
            let x = size.width * CGFloat(i) / CGFloat(steps)
            let angle = Double(i) / Double(steps) * .pi * 2 * length + phase
            path.addLine(to: CGPoint(x: x, y: surface + amplitude * CGFloat(sin(angle))))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
}

/// 끝났는데 확인하지 않았을 때 그림도 숫자처럼 깜빡인다.
struct Blink: ViewModifier {
    let on: Bool
    @State private var visible = true

    func body(content: Content) -> some View {
        content
            .opacity(on && !visible ? 0.2 : 1)
            .task(id: on) {
                visible = true
                guard on else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.easeInOut(duration: 0.2)) { visible.toggle() }
                }
            }
    }
}

/// 모양별 창 크기 규칙. 모양을 바꾸면 지금 크기에서 가장 적게 바꿔 내용이 다 들어가게 맞춘다.
enum VisualLayout {
    /// 높이의 최솟값. 이보다 얇아지면 쓸 수 없다.
    static func minHeight(_ style: VisualStyle) -> CGFloat {
        switch style {
        case .digits, .bar, .water: 44
        case .ring, .pie: 48
        case .ringDigits: 96
        }
    }

    /// 정해진 가로세로 비율(가로/세로). nil이면 내용 폭에 맞춘다.
    static func aspect(_ style: VisualStyle, smallDigits: Bool) -> CGFloat? {
        switch style {
        case .ringDigits: 1
        case .ring, .pie: smallDigits ? nil : 1
        default: nil
        }
    }

    /// 이 높이에서 내용이 다 들어가는 최소 폭.
    /// 숫자 모양: 글자 크기(창 높이 대비)와 좌우 여백.
    static let digitsScale: CGFloat = 0.86
    static let digitsInset: CGFloat = 0.1

    /// 글자 크기 설정을 곱한 크기. 창 높이의 95%를 넘지 않는다.
    static func scaled(_ size: CGFloat, height h: CGFloat, settings: AppSettings) -> CGFloat {
        min(size * CGFloat(settings.textScale), h * 0.95)
    }

    static func minWidth(_ style: VisualStyle, height h: CGFloat, text: String, settings: AppSettings) -> CGFloat {
        let small = settings.showDigitsWithVisual && style.canShowSmallDigits
        switch style {
        case .digits:
            return textWidth(text, size: scaled(h * digitsScale, height: h, settings: settings), settings: settings) + h * digitsInset * 2 + 4
        case .ringDigits:
            return h
        case .ring, .pie:
            return small ? h * 0.78 + h * 0.1 + textWidth(text, size: scaled(h * 0.46, height: h, settings: settings), settings: settings) + h * 0.3 : h
        case .bar:
            return max(h * 1.6, small ? textWidth(text, size: scaled(h * 0.44, height: h, settings: settings), settings: settings) + h * 0.3 : 0)
        case .water:
            return max(h, small ? textWidth(text, size: scaled(h * 0.56, height: h, settings: settings), settings: settings) + h * 0.3 : 0)
        }
    }

    /// 화면 글꼴로 실제 폭을 잰다. 숫자는 모두 같은 폭이므로 지금 글자로 재면 된다.
    static func textWidth(_ text: String, size: CGFloat, settings: AppSettings) -> CGFloat {
        let weight: NSFont.Weight = switch settings.digitWeight {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        }
        var font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        let design: NSFontDescriptor.SystemDesign? = switch settings.digitFont {
        case .standard: nil
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
        if let design, let descriptor = font.fontDescriptor.withDesign(design) {
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}
