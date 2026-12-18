import SwiftUI
import TimerCore

/// 유리 위에 숫자 하나. 마우스를 올리면 작은 버튼이 나타나고, 숫자를 치면 바로 입력 모드가 된다.
struct FloatingTimerView: View {
    let controller: TimerController
    let settings: AppSettings
    let windows: WindowCoordinator

    @State private var hovering = false
    @State private var inputMode = false
    @State private var text = ""
    @State private var shake = 0
    @FocusState private var focus: Field?

    private enum Field { case surface, input }

    var body: some View {
        GeometryReader { geo in
            let p = TimerPresentation(controller: controller, settings: settings)
            let radius = min(geo.size.height * 0.32, 30)
            ZStack {
                if inputMode {
                    input(height: geo.size.height)
                } else {
                    TimerDigits(presentation: p, settings: settings, size: geo.size.height * 0.66,
                                onGlass: settings.theme.isGlass)
                        .padding(.horizontal, geo.size.height * 0.16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if hovering && !inputMode {
                    hoverControls(p, height: geo.size.height)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .themedBackground(settings.theme, cornerRadius: radius)
        }
        .gesture(WindowDragGesture())
        .onTapGesture(count: 1) { tapped() }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .focusable()
        .focusEffectDisabled()
        .focused($focus, equals: .surface)
        .onKeyPress(phases: .down, action: keyPressed)
        .onAppear { focus = .surface }
        .contextMenu { contextMenu }
    }

    // MARK: Parts

    private func input(height: CGFloat) -> some View {
        TextField("25 · 15:30", text: $text)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            .font(.system(size: max(14, height * 0.34), weight: settings.digitWeight.weight,
                          design: settings.digitFont.design))
            .focused($focus, equals: .input)
            .padding(.horizontal, height * 0.2)
            .modifier(Shake(amount: shake))
            .onSubmit(submit)
            .onKeyPress(.escape) {
                endInput()
                return .handled
            }
            .onChange(of: focus) { _, new in
                if new != .input && inputMode && text.isEmpty { endInput() }
            }
    }

    private func hoverControls(_ p: TimerPresentation, height: CGFloat) -> some View {
        let size = max(18, min(28, height * 0.2))
        return VStack {
            Spacer()
            HStack(spacing: 6) {
                Spacer()
                if p.hasSession && !p.isFinished {
                    glassButton(p.isPaused ? "play.fill" : "pause.fill", size: size,
                                label: p.isPaused ? "Resume" : "Pause") { controller.togglePause() }
                }
                if p.hasSession {
                    glassButton("xmark", size: size, label: "Stop") { controller.stop() }
                } else {
                    glassButton("plus", size: size, label: "New Timer") { beginInput("") }
                }
            }
            .padding(height * 0.08)
        }
    }

    private func glassButton(_ symbol: String, size: CGFloat, label: LocalizedStringKey,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .frame(width: size, height: size)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }

    @ViewBuilder private var contextMenu: some View {
        if let s = controller.session {
            if !s.isFinished {
                Button(s.isPaused ? "Resume" : "Pause") { controller.togglePause() }
            }
            Button("Add 1 Minute") { controller.adjust(by: 60) }
            Button("Add 5 Minutes") { controller.adjust(by: 300) }
            Button("Stop") { controller.stop() }
            Divider()
        }
        Button("New Timer…") { beginInput("") }
        Divider()
        Toggle("Keep on Top", isOn: Binding(get: { settings.alwaysOnTop }, set: { settings.alwaysOnTop = $0 }))
        Menu("Size") {
            Button("Small") { windows.resizeFloating(height: 64) }
            Button("Medium") { windows.resizeFloating(height: 110) }
            Button("Large") { windows.resizeFloating(height: 200) }
        }
        Menu("Theme") {
            ForEach(ThemeKind.allCases) { theme in
                Toggle(String(localized: theme.title), isOn: Binding(
                    get: { settings.theme == theme }, set: { if $0 { settings.theme = theme } }))
            }
        }
        Divider()
        Button("Settings…") { windows.showSettings() }
        Button("Hide Floating Timer") { windows.toggleFloating() }
    }

    // MARK: Actions

    private func tapped() {
        if controller.isAlarming {
            controller.acknowledge()
        } else if controller.session == nil {
            beginInput("")
        }
    }

    private func keyPressed(_ press: KeyPress) -> KeyPress.Result {
        guard !inputMode else { return .ignored }
        if controller.isAlarming, press.key == .return || press.key == .escape || press.key == .space {
            controller.acknowledge()
            return .handled
        }
        if press.key == .space {
            controller.togglePause()
            return .handled
        }
        if press.key == .return {
            beginInput("")
            return .handled
        }
        // 숫자·부호·글자를 치면 그 글자로 입력을 시작한다.
        let chars = press.characters
        guard press.modifiers.isDisjoint(with: [.command, .control]),
              let first = chars.unicodeScalars.first,
              CharacterSet.alphanumerics.contains(first) || "+-:/".unicodeScalars.contains(first)
        else { return .ignored }
        beginInput(chars)
        return .handled
    }

    private func beginInput(_ initial: String) {
        text = initial
        withAnimation(.snappy(duration: 0.18)) { inputMode = true }
        Task { @MainActor in focus = .input }
    }

    private func endInput() {
        text = ""
        withAnimation(.snappy(duration: 0.18)) { inputMode = false }
        focus = .surface
    }

    private func submit() {
        if text.trimmingCharacters(in: .whitespaces).isEmpty {
            endInput()
        } else if controller.submit(text) {
            endInput()
        } else {
            withAnimation(.default) { shake += 1 }
        }
    }
}
