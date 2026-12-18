import SwiftUI
import TimerCore

@Observable
final class PopoverModel {
    var text = ""
    var selection: Int?
    var showError = false
    var shake = 0
    /// 팝오버를 열 때마다 바뀌어서 입력창에 포커스를 다시 준다.
    var openCount = 0

    func reset() {
        text = ""
        selection = nil
        showError = false
        openCount += 1
    }
}

/// 메뉴바 숫자를 누르면 뜨는 입력창. Spotlight처럼 바로 치고 Enter.
struct PopoverView: View {
    @Bindable var model: PopoverModel
    let controller: TimerController
    let settings: AppSettings
    let windows: WindowCoordinator
    let close: () -> Void

    @FocusState private var fieldFocused: Bool

    private var suggestions: [String] { controller.recents.suggestions }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if controller.session != nil {
                currentTimer
                Divider().opacity(0.4)
            }
            inputField
            if model.showError {
                Text("Try 25, 1h 30m, 15:30, 3pm, +5 or 25/5")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            if !suggestions.isEmpty {
                suggestionList
            }
            footer
        }
        .padding(14)
        .frame(width: 272)
        .animation(.snappy(duration: 0.2), value: model.showError)
        .onChange(of: model.openCount, initial: true) {
            fieldFocused = true
        }
    }

    // MARK: Parts

    private var currentTimer: some View {
        let p = TimerPresentation(controller: controller, settings: settings)
        return HStack(alignment: .center, spacing: 8) {
            TimerDigits(presentation: p, settings: settings, size: 34, onGlass: false)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !p.isFinished {
                iconButton(p.isPaused ? "play.fill" : "pause.fill",
                           label: p.isPaused ? "Resume" : "Pause") { controller.togglePause() }
            }
            iconButton("xmark", label: "Stop") { controller.stop() }
        }
    }

    private var inputField: some View {
        TextField("25 · 1h 30m · 15:30 · 25/5", text: $model.text)
            .textFieldStyle(.plain)
            .font(.system(size: 17, weight: .regular))
            .focused($fieldFocused)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .modifier(Shake(amount: model.shake))
            .onSubmit(submit)
            .onChange(of: model.text) {
                model.showError = false
                if !model.text.isEmpty { model.selection = nil }
            }
            .onKeyPress(.downArrow) {
                moveSelection(1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                moveSelection(-1)
                return .handled
            }
            .onKeyPress(.escape) {
                close()
                return .handled
            }
    }

    private var suggestionList: some View {
        VStack(spacing: 2) {
            ForEach(Array(suggestions.enumerated()), id: \.element) { index, item in
                SuggestionRow(text: item,
                              isFavorite: controller.recents.isFavorite(item),
                              isSelected: model.selection == index,
                              start: { start(item) },
                              toggleFavorite: { controller.toggleFavorite(item) },
                              remove: { controller.removeRecent(item) })
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            iconButton("macwindow",
                       label: settings.showFloatingWindow ? "Hide Floating Timer" : "Show Floating Timer") {
                windows.toggleFloating()
            }
            .foregroundStyle(settings.showFloatingWindow ? AnyShapeStyle(settings.accent.color) : AnyShapeStyle(.secondary))
            Spacer()
            iconButton("gearshape", label: "Settings…") {
                close()
                windows.showSettings()
            }
        }
        .foregroundStyle(.secondary)
    }

    private func iconButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }

    // MARK: Actions

    private func moveSelection(_ delta: Int) {
        guard !suggestions.isEmpty, model.text.isEmpty else { return }
        let next = (model.selection ?? (delta > 0 ? -1 : suggestions.count)) + delta
        model.selection = min(max(next, 0), suggestions.count - 1)
    }

    private func submit() {
        if model.text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let i = model.selection, suggestions.indices.contains(i) { start(suggestions[i]) }
            return
        }
        if controller.submit(model.text) {
            close()
        } else {
            model.showError = true
            withAnimation(.default) { model.shake += 1 }
        }
    }

    private func start(_ canonical: String) {
        if controller.submit(canonical) { close() }
    }
}

private struct SuggestionRow: View {
    let text: String
    let isFavorite: Bool
    let isSelected: Bool
    let start: () -> Void
    let toggleFavorite: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isFavorite ? "star.fill" : "clock.arrow.circlepath")
                .font(.system(size: 11))
                .foregroundStyle(isFavorite ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
                .frame(width: 16)
            Text(text)
                .font(.system(size: 13).monospacedDigit())
            Spacer()
            if hovering {
                Button(action: toggleFavorite) {
                    Image(systemName: isFavorite ? "star.slash" : "star")
                }
                .buttonStyle(.borderless)
                .help(isFavorite ? Text("Remove from Favorites") : Text("Add to Favorites"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(isSelected || hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: start)
        .contextMenu {
            Button(isFavorite ? "Remove from Favorites" : "Add to Favorites", action: toggleFavorite)
            if !isFavorite { Button("Remove from Recents", action: remove) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, start)
    }
}

/// 잘못 입력하면 입력창을 살짝 흔든다.
struct Shake: GeometryEffect {
    /// 정수 사이를 애니메이션하는 동안 좌우로 두 번 흔들리고, 정수에서는 제자리다.
    var animatableData: CGFloat

    init(amount: Int) {
        animatableData = CGFloat(amount)
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 4), y: 0))
    }
}
