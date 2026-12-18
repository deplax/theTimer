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
        case .solidDark: .dark
        case .solidLight: .light
        default: nil
        }
    }
}

/// 테마에 맞는 바탕. 유리 테마는 Liquid Glass(`glassEffect`)를 쓴다. (이전 앱의 B9: 블러가 두 겹이던 문제)
struct ThemedBackground: ViewModifier {
    let theme: ThemeKind
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let resolved = theme.resolved(reduceTransparency: reduceTransparency)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            switch resolved {
            case .glassClear:
                content.glassEffect(.clear, in: shape)
            case .glassRegular:
                content.glassEffect(.regular, in: shape)
            case .solidDark:
                content.background(Color(white: 0.11), in: shape)
            case .solidLight:
                content.background(Color(white: 0.97), in: shape)
            case .system:
                content.background(Color(nsColor: .windowBackgroundColor), in: shape)
            }
        }
        .modifier(ForcedColorScheme(scheme: resolved.forcedColorScheme))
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
    func themedBackground(_ theme: ThemeKind, cornerRadius: CGFloat) -> some View {
        modifier(ThemedBackground(theme: theme, cornerRadius: cornerRadius))
    }
}

/// 숫자 하나. 가는 굵기, 고정폭 숫자, 상태에 따른 색과 깜빡임.
struct TimerDigits: View {
    let presentation: TimerPresentation
    let settings: AppSettings
    var size: CGFloat
    var onGlass: Bool

    @State private var blinkOn = true

    var body: some View {
        digits
            .font(.system(size: size, weight: settings.digitWeight.weight, design: settings.digitFont.design))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.05)
            .shadow(color: onGlass ? .black.opacity(0.18) : .clear, radius: 6, y: 1)
            .opacity(presentation.blinking && !blinkOn ? 0.15 : 1)
            .contentTransition(.numericText(countsDown: true))
            .animation(.snappy(duration: 0.25), value: presentation.text)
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

    private var color: Color {
        switch presentation.tone {
        case .normal: .primary
        case .dimmed: .secondary
        case .idle: Color.primary.opacity(0.28)
        case .accent: settings.accent.color
        case .rest: Color(nsColor: .systemTeal)
        }
    }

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
