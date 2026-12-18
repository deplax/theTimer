import SwiftUI
import TimerCore

extension ThemeKind {
    /// 손쉬운 사용의 "투명도 줄이기"가 켜져 있으면 유리 대신 불투명 배경을 쓴다.
    func resolved(reduceTransparency: Bool) -> ThemeKind {
        reduceTransparency && isGlass ? .system : self
    }

    /// 강제로 정할 색 모드. nil이면 시스템을 따른다.
    var forcedColorScheme: ColorScheme? {
        switch self {
        case .solidDark, .digitsOnly: .dark
        case .solidLight: .light
        default: nil
        }
    }
}

/// 테마에 맞는 바탕.
/// - 유리 테마: 창이 활성일 때는 Liquid Glass. 비활성일 때 macOS는 유리를 납작한 회색으로 그리므로,
///   그때는 늘 활성 상태로 유지되는 블러(NSVisualEffectView)와 옅은 가장자리 빛으로 바꿔 그린다.
/// - 숫자만: 바탕 없음. 클릭이 뒤로 새지 않게 거의 보이지 않는 막만 깐다.
/// - strength: 배경 진하기(0~1). 유리에는 덧칠하는 양(어두운 화면은 검게, 밝은 화면은 희게), 나머지는 바탕의 진하기.
struct ThemedBackground: ViewModifier {
    let theme: ThemeKind
    let cornerRadius: CGFloat
    var strength: Double?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let resolved = theme.resolved(reduceTransparency: reduceTransparency)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let level = strength ?? resolved.defaultBackground
        // 클릭이 창 뒤로 새지 않을 만큼은 늘 남긴다.
        let floor = 0.012
        Group {
            switch resolved {
            case .glassClear, .glassRegular:
                let tint = (colorScheme == .dark ? Color.black : Color.white).opacity(level * 0.7)
                if appearsActive {
                    content
                        .background(tint, in: shape)
                        .glassEffect(resolved == .glassClear ? .clear : .regular, in: shape)
                } else {
                    content
                        .background(tint, in: shape)
                        .background {
                            VisualEffectBlur(cornerRadius: cornerRadius,
                                             alpha: resolved == .glassClear ? 0.55 : 1)
                        }
                        .overlay { GlassEdge(shape: shape) }
                }
            case .digitsOnly:
                content.background(Color.black.opacity(max(floor, level * 0.75)), in: shape)
            case .solidDark:
                content.background(Color(white: 0.11).opacity(max(floor, level)), in: shape)
            case .solidLight:
                content.background(Color(white: 0.97).opacity(max(floor, level)), in: shape)
            case .system:
                content.background(Color(nsColor: .windowBackgroundColor).opacity(max(floor, level)), in: shape)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: appearsActive)
        .modifier(ForcedColorScheme(scheme: resolved.forcedColorScheme))
    }
}

/// 비활성일 때 유리 대신 쓰는 블러. state를 .active로 고정해서 창이 비활성이어도 회색이 되지 않는다.
struct VisualEffectBlur: NSViewRepresentable {
    let cornerRadius: CGFloat
    var alpha: CGFloat = 1

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.alphaValue = alpha
        view.maskImage = Self.mask(cornerRadius)
    }

    /// 둥근 모서리 마스크. 가운데는 늘어나고 모서리는 그대로인 이미지.
    static func mask(_ radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// 유리처럼 보이게 하는 옅은 가장자리 빛. 위쪽이 조금 더 밝다.
private struct GlassEdge<S: InsettableShape>: View {
    let shape: S
    var body: some View {
        shape.strokeBorder(
            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08), .white.opacity(0.18)],
                           startPoint: .top, endPoint: .bottom),
            lineWidth: 1)
        .allowsHitTesting(false)
    }
}

/// 테마가 색 모드를 정하면 그것을, 아니면 시스템 모양을 따른다.
struct ForcedColorScheme: ViewModifier {
    let scheme: ColorScheme?
    func body(content: Content) -> some View {
        if let scheme {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

extension View {
    func themedBackground(_ theme: ThemeKind, cornerRadius: CGFloat, strength: Double? = nil) -> some View {
        modifier(ThemedBackground(theme: theme, cornerRadius: cornerRadius, strength: strength))
    }
}

/// 숫자 하나. 가는 굵기, 고정폭 숫자, 상태에 따른 색과 깜빡임.
struct TimerDigits: View {
    let presentation: TimerPresentation
    let settings: AppSettings
    var size: CGFloat
    var onGlass: Bool
    /// "숫자만" 테마: 바탕이 없으니 어떤 배경화면 위에서도 읽히게 그림자를 짙게 준다.
    var strongShadow = false
    /// 옆에 링·막대 같은 그림이 있으면 색은 그림이 맡고 숫자는 무채색으로 둔다.
    var hasGraphic = true

    private var shadowColor: Color {
        strongShadow ? .black.opacity(0.6) : onGlass ? .black.opacity(0.18) : .clear
    }

    @State private var blinkOn = true

    var body: some View {
        digits
            .font(.system(size: size, weight: settings.digitWeight.weight, design: settings.digitFont.design))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.05)
            .shadow(color: shadowColor, radius: strongShadow ? 2 : 6, y: 1)
            .shadow(color: strongShadow ? .black.opacity(0.45) : .clear, radius: 10)
            .opacity(presentation.blinking && !blinkOn ? 0.15 : 1)
            .contentTransition(presentation.isFast ? .identity : .numericText(countsDown: !presentation.isStopwatch))
            .animation(presentation.isFast ? nil : .snappy(duration: 0.25), value: presentation.text)
            .accessibilityLabel(presentation.accessibilityLabel)
            .task(id: presentation.blinking) {
                blinkOn = true
                guard presentation.blinking else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.easeInOut(duration: 0.2)) { blinkOn.toggle() }
                }
            }
    }

    private var color: Color { presentation.digitColor(settings, hasGraphic: hasGraphic) }

    @ViewBuilder private var digits: some View {
        if presentation.colonDimmed {
            let parts = presentation.text.split(separator: ":", omittingEmptySubsequences: false)
            parts.enumerated().reduce(Text("")) { acc, item in
                let piece = Text(String(item.element)).foregroundStyle(color)
                let colon = Text(":").foregroundStyle(color.opacity(0.3))
                return item.offset == 0 ? piece : Text("\(acc)\(colon)\(piece)")
            }
        } else {
            Text(presentation.text).foregroundStyle(color)
        }
    }
}
