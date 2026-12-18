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
    /// 설정 화면의 모양 카드처럼 지금 설정과 다른 모양을 그릴 때
    var styleOverride: VisualStyle?
    var smallDigitsOverride: Bool?
    private var style: VisualStyle { styleOverride ?? settings.visualStyle }
    private var small: Bool { (smallDigitsOverride ?? settings.showDigitsWithVisual) && style.canShowSmallDigits }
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
        case .flip:
            FlipDigits(presentation: presentation, settings: settings,
                       size: VisualLayout.scaled(h * VisualLayout.flipScale, height: h, settings: settings),
                       strongShadow: strongShadow)
        case .ticks:
            let side = min(size.width, h)
            ZStack {
                TickRing(fraction: presentation.remainingFraction, color: color)
                    .frame(width: side * 0.9, height: side * 0.9)
                    .modifier(Blink(on: presentation.blinking))
                digits(size: side * 0.27)
                    .frame(width: side * 0.62)
            }
        case .dots:
            VStack(spacing: h * 0.1) {
                if small { digits(size: h * 0.42) }
                DotRow(fraction: presentation.remainingFraction, color: color, dot: max(4, h * (small ? 0.09 : 0.14)))
                    .frame(width: size.width * 0.8)
            }
            .modifier(Blink(on: presentation.blinking))
        case .orb, .hourglass, .tomato:
            HStack(spacing: h * 0.1) {
                Group {
                    switch style {
                    case .orb:
                        GlowOrb(fraction: presentation.remainingFraction,
                                color: presentation.tone == .normal ? settings.accent.color : color,
                                breathing: presentation.hasSession && !presentation.isPaused && !presentation.isFinished
                                    && !reduceMotion)
                    case .hourglass:
                        Hourglass(fraction: presentation.remainingFraction, color: color,
                                  flowing: presentation.hasSession && !presentation.isPaused && !presentation.isFinished)
                            .aspectRatio(0.72, contentMode: .fit)
                    default:
                        Tomato(fraction: presentation.remainingFraction, dimmed: presentation.tone == .dimmed)
                    }
                }
                .frame(width: h * 0.8, height: h * 0.8)
                if small { digits(size: h * 0.46) }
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

/// 플립 시계: 단위마다 카드 한 장, 가운데에 접히는 선. 숫자는 굴러가듯 바뀐다.
private struct FlipDigits: View {
    let presentation: TimerPresentation
    let settings: AppSettings
    let size: CGFloat
    let strongShadow: Bool

    var body: some View {
        let parts = presentation.text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        HStack(spacing: size * 0.1) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Text(":")
                        .font(.system(size: size * 0.7, weight: settings.digitWeight.weight, design: settings.digitFont.design))
                        .foregroundStyle(.secondary)
                }
                card(part)
            }
        }
    }

    private func card(_ text: String) -> some View {
        var p = presentation
        p.text = text
        p.colonDimmed = false
        let shape = RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
        return TimerDigits(presentation: p, settings: settings, size: size, onGlass: false,
                           strongShadow: strongShadow, hasGraphic: false)
            .padding(.horizontal, size * 0.12)
            .padding(.vertical, size * 0.04)
            .background {
                shape.fill(Color.primary.opacity(0.1))
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    .overlay(Rectangle().fill(Color.black.opacity(0.28)).frame(height: max(1, size * 0.02)))
            }
    }
}

/// 시계 눈금 60개. 남은 만큼 켜져 있고 12시부터 시계 방향으로 꺼진다.
private struct TickRing: View {
    let fraction: Double
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let count = 60
            let lit = fraction <= 0 ? 0 : Int((fraction * Double(count)).rounded(.up))
            for i in 0..<count {
                let angle = Double(i) / Double(count) * 2 * .pi - .pi / 2
                let major = i % 5 == 0
                let outer = side / 2
                let inner = outer - side * (major ? 0.1 : 0.065)
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
                // 남은 눈금: 끝(시계 방향 앞쪽)부터 꺼진다.
                let on = i < lit
                ctx.stroke(path, with: .color(on ? color : color.opacity(0.15)),
                           style: StrokeStyle(lineWidth: side * (major ? 0.022 : 0.014), lineCap: .round))
            }
        }
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}

/// 점 한 줄. 남은 만큼 켜져 있고, 지금 줄어드는 점은 반쯤 흐려진다.
private struct DotRow: View {
    let fraction: Double
    let color: Color
    let dot: CGFloat
    private let count = 12

    var body: some View {
        let exact = max(0, min(1, fraction)) * Double(count)
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                let level = max(0, min(1, exact - Double(i)))
                Circle()
                    .fill(color.opacity(0.15 + 0.85 * level))
                    .frame(width: dot, height: dot)
                    .scaleEffect(0.75 + 0.25 * level)
                    .frame(maxWidth: .infinity)
            }
        }
        .animation(.linear(duration: 1), value: fraction)
    }
}

/// 빛 구슬: 남은 만큼의 크기로 은은하게 빛나며, 도는 동안 천천히 숨 쉰다.
private struct GlowOrb: View {
    let fraction: Double
    let color: Color
    let breathing: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !breathing)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let breath = breathing ? 1 + 0.035 * sin(t * 1.6) : 1
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let scale = (0.3 + 0.7 * sqrt(max(0, min(1, fraction)))) * breath
                ZStack {
                    Circle().strokeBorder(color.opacity(0.18), lineWidth: max(1, side * 0.012))
                    Circle()
                        .fill(RadialGradient(colors: [color.opacity(0.95), color.opacity(0.55), color.opacity(0.05)],
                                             center: .init(x: 0.42, y: 0.38), startRadius: 0, endRadius: side * 0.5))
                        .scaleEffect(scale)
                        .shadow(color: color.opacity(0.55), radius: side * 0.12)
                        .animation(.easeInOut(duration: 1), value: fraction)
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// 모래시계: 위 모래가 줄고 아래가 쌓인다. 도는 동안 가는 모래 줄기가 흐른다.
private struct Hourglass: View {
    let fraction: Double
    let color: Color
    let flowing: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top = h * 0.06, bottom = h * 0.94, neck = h * 0.5
            let f = max(0, min(1, fraction))
            let topBulb = bulb(w: w, from: top, to: neck, wideAtTop: true)
            let bottomBulb = bulb(w: w, from: neck, to: bottom, wideAtTop: false)
            // 모래 양은 깊이의 제곱에 비례한다(목 쪽이 좁으니까).
            let topDepth = (neck - top) * sqrt(f)
            let pile = (bottom - neck) * (1 - sqrt(1 - (1 - f) * 0.92))
            ctx.drawLayer { layer in
                layer.clip(to: topBulb)
                layer.fill(Path(CGRect(x: 0, y: neck - topDepth, width: w, height: topDepth)), with: .color(color))
            }
            ctx.drawLayer { layer in
                layer.clip(to: bottomBulb)
                var mound = Path()
                mound.move(to: CGPoint(x: 0, y: bottom))
                mound.addLine(to: CGPoint(x: 0, y: bottom - pile * 0.7))
                mound.addQuadCurve(to: CGPoint(x: w, y: bottom - pile * 0.7),
                                   control: CGPoint(x: w / 2, y: bottom - pile * 1.5))
                mound.addLine(to: CGPoint(x: w, y: bottom))
                mound.closeSubpath()
                layer.fill(mound, with: .color(color))
            }
            if flowing && f > 0.001 && f < 0.999 {
                var stream = Path()
                stream.move(to: CGPoint(x: w / 2, y: neck))
                stream.addLine(to: CGPoint(x: w / 2, y: bottom - pile * 1.1))
                ctx.stroke(stream, with: .color(color.opacity(0.8)), lineWidth: max(1, w * 0.025))
            }
            var glass = topBulb
            glass.addPath(bottomBulb)
            ctx.stroke(glass, with: .color(color.opacity(0.35)), lineWidth: max(1, w * 0.035))
            // 위아래 받침
            for y in [top, bottom] {
                ctx.fill(Path(roundedRect: CGRect(x: w * 0.02, y: y - h * 0.025, width: w * 0.96, height: h * 0.05),
                              cornerRadius: h * 0.025), with: .color(color.opacity(0.55)))
            }
        }
        .animation(.linear(duration: 1), value: fraction)
    }

    /// 둥근 깔때기 한쪽. 넓은 쪽에서 목으로 부드럽게 좁아진다.
    private func bulb(w: CGFloat, from y0: CGFloat, to y1: CGFloat, wideAtTop: Bool) -> Path {
        let wideY = wideAtTop ? y0 : y1, narrowY = wideAtTop ? y1 : y0
        let left = w * 0.1, right = w * 0.9, neckHalf = w * 0.05
        var p = Path()
        p.move(to: CGPoint(x: left, y: wideY))
        p.addLine(to: CGPoint(x: right, y: wideY))
        p.addCurve(to: CGPoint(x: w / 2 + neckHalf, y: narrowY),
                   control1: CGPoint(x: right, y: (wideY + narrowY) / 2),
                   control2: CGPoint(x: w / 2 + neckHalf, y: (wideY * 0.25 + narrowY * 0.75)))
        p.addLine(to: CGPoint(x: w / 2 - neckHalf, y: narrowY))
        p.addCurve(to: CGPoint(x: left, y: wideY),
                   control1: CGPoint(x: w / 2 - neckHalf, y: (wideY * 0.25 + narrowY * 0.75)),
                   control2: CGPoint(x: left, y: (wideY + narrowY) / 2))
        p.closeSubpath()
        return p
    }
}

/// 토마토 타이머: 남은 만큼의 부채꼴이 빨갛고, 위에 꼭지와 잎.
private struct Tomato: View {
    let fraction: Double
    let dimmed: Bool
    private static let red = Color(nsColor: Palette.rgb(0.93, 0.42, 0.36))
    private static let leaf = Color(nsColor: Palette.rgb(0.45, 0.70, 0.45))

    var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            let body = CGRect(x: (size.width - side * 0.9) / 2, y: side * 0.16, width: side * 0.9, height: side * 0.8)
            let ellipse = Path(ellipseIn: body)
            ctx.fill(ellipse, with: .color(Self.red.opacity(0.18)))
            let f = max(0, min(1, fraction))
            if f > 0 {
                ctx.drawLayer { layer in
                    layer.clip(to: ellipse)
                    var wedge = Path()
                    let c = CGPoint(x: body.midX, y: body.midY)
                    wedge.move(to: c)
                    wedge.addArc(center: c, radius: side, startAngle: .degrees(-90),
                                 endAngle: .degrees(-90 + 360 * f), clockwise: false)
                    wedge.closeSubpath()
                    layer.fill(wedge, with: .color(Self.red))
                }
            }
            // 볼의 반짝임
            ctx.fill(Path(ellipseIn: CGRect(x: body.minX + body.width * 0.18, y: body.minY + body.height * 0.18,
                                            width: body.width * 0.18, height: body.height * 0.1)),
                     with: .color(.white.opacity(0.35)))
            // 잎 다섯 장과 꼭지
            let top = CGPoint(x: body.midX, y: body.minY + side * 0.02)
            for i in 0..<5 {
                let angle = Angle.degrees(-90 + Double(i) * 72 + 36)
                var leaf = Path()
                leaf.addEllipse(in: CGRect(x: -side * 0.13, y: -side * 0.035, width: side * 0.13, height: side * 0.07))
                ctx.fill(leaf.applying(CGAffineTransform(rotationAngle: angle.radians)
                                        .concatenating(CGAffineTransform(scaleX: 1, y: 0.6))
                                        .concatenating(CGAffineTransform(translationX: top.x, y: top.y))),
                         with: .color(Self.leaf))
            }
            var stem = Path()
            stem.move(to: top)
            stem.addQuadCurve(to: CGPoint(x: top.x + side * 0.05, y: top.y - side * 0.12),
                              control: CGPoint(x: top.x - side * 0.01, y: top.y - side * 0.08))
            ctx.stroke(stem, with: .color(Self.leaf), style: StrokeStyle(lineWidth: side * 0.035, lineCap: .round))
        }
        .opacity(dimmed ? 0.5 : 1)
        .animation(.linear(duration: 1), value: fraction)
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
        case .digits, .bar, .water, .flip, .dots: 44
        case .ring, .pie, .orb, .hourglass, .tomato: 48
        case .ringDigits, .ticks: 96
        }
    }

    /// 정해진 가로세로 비율(가로/세로). nil이면 내용 폭에 맞춘다.
    static func aspect(_ style: VisualStyle, smallDigits: Bool) -> CGFloat? {
        switch style {
        case .ringDigits, .ticks: 1
        case .ring, .pie, .orb, .hourglass, .tomato: smallDigits ? nil : 1
        default: nil
        }
    }

    /// 이 높이에서 내용이 다 들어가는 최소 폭.
    /// 숫자 모양: 글자 크기(창 높이 대비)와 좌우 여백.
    static let digitsScale: CGFloat = 0.86
    static let digitsInset: CGFloat = 0.1
    /// 플립 시계 카드 안 글자 크기(창 높이 대비)
    static let flipScale: CGFloat = 0.6

    /// 글자 크기 설정을 곱한 크기. 창 높이의 95%를 넘지 않는다.
    static func scaled(_ size: CGFloat, height h: CGFloat, settings: AppSettings) -> CGFloat {
        min(size * CGFloat(settings.textScale), h * 0.95)
    }

    static func minWidth(_ style: VisualStyle, height h: CGFloat, text: String, settings: AppSettings) -> CGFloat {
        let small = settings.showDigitsWithVisual && style.canShowSmallDigits
        switch style {
        case .digits:
            return textWidth(text, size: scaled(h * digitsScale, height: h, settings: settings), settings: settings) + h * digitsInset * 2 + 4
        case .ringDigits, .ticks:
            return h
        case .flip:
            let size = scaled(h * flipScale, height: h, settings: settings)
            let groups = CGFloat(text.split(separator: ":").count)
            return textWidth(text, size: size, settings: settings) + groups * size * 0.34 + h * 0.3
        case .dots:
            return max(h * 1.8, small ? textWidth(text, size: scaled(h * 0.42, height: h, settings: settings), settings: settings) + h * 0.3 : 0)
        case .ring, .pie, .orb, .hourglass, .tomato:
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
