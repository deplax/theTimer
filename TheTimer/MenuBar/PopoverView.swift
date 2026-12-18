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

/// 입력창 아래 목록의 한 줄: 프리셋, 즐겨찾기, 최근
struct Suggestion: Identifiable, Hashable {
    enum Kind { case preset, favorite, recent }
    var id: String
    var title: String
    var input: String
    var kind: Kind
    var tint: String?
    var sound: String?
}

/// 메뉴바 숫자를 누르면 뜨는 패널. 지금 도는 타이머 목록과 입력창(Spotlight처럼 바로 치고 Enter).
struct PopoverView: View {
    @Bindable var model: PopoverModel
    let controller: TimerController
    let settings: AppSettings
    let windows: WindowCoordinator
    let close: () -> Void

    @FocusState private var fieldFocused: Bool

    private var suggestions: [Suggestion] {
        let presets = settings.presets.map {
            Suggestion(id: "p" + $0.id.uuidString, title: $0.name.isEmpty ? $0.input : $0.name, input: $0.input,
                       kind: .preset, tint: $0.tint, sound: $0.sound)
        }
        let presetInputs = Set(settings.presets.map(\.input))
        let recents = controller.recents.suggestions.filter { !presetInputs.contains($0) }.map {
            Suggestion(id: "r" + $0, title: $0, input: $0,
                       kind: controller.recents.isFavorite($0) ? .favorite : .recent)
        }
        return presets + recents
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !controller.items.isEmpty {
                timerList
                Divider().opacity(0.4)
            }
            inputField
            if model.showError || controller.lastError != nil {
                Text(controller.lastError ?? String(localized: "Type minutes (25) or a time (15:30)"))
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
        .frame(width: 280)
        .themedBackground(settings.theme.withBackground, cornerRadius: 20)
        .animation(.snappy(duration: 0.2), value: model.showError)
        .animation(.snappy(duration: 0.2), value: controller.items.map(\.id))
        .onChange(of: model.openCount, initial: true) {
            fieldFocused = true
        }
    }

    // MARK: Parts

    /// 타이머가 하나면 크게, 여럿이면 줄마다 하나.
    private var timerList: some View {
        let single = controller.items.count == 1
        return VStack(spacing: single ? 0 : 4) {
            ForEach(controller.items.reversed()) { item in
                TimerRow(item: item, controller: controller, settings: settings, large: single,
                         pinned: controller.pinnedID == item.id,
                         present: {
                             close()
                             windows.present(item.id)
                         })
            }
        }
    }

    private var inputField: some View {
        TextField(controller.items.isEmpty ? "25 min" : "New timer: 25 min", text: $model.text)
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
            ForEach(Array(suggestions.prefix(8).enumerated()), id: \.element) { index, item in
                SuggestionRow(suggestion: item,
                              isSelected: model.selection == index,
                              start: { start(item) },
                              toggleFavorite: { controller.toggleFavorite(item.input) },
                              remove: { controller.removeRecent(item.input) })
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            iconButton(settings.showFloatingWindow ? "macwindow.on.rectangle" : "macwindow",
                       label: settings.showFloatingWindow ? "Hide Floating Timer" : "Show Floating Timer") {
                windows.toggleFloating()
            }
            .foregroundStyle(settings.showFloatingWindow ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            iconButton(settings.muted ? "speaker.slash.fill" : "speaker.wave.2",
                       label: settings.muted ? "Unmute" : "Mute") {
                settings.muted.toggle()
            }
            .foregroundStyle(settings.muted ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            Spacer()
            iconButton("chart.bar", label: "History") {
                close()
                windows.showStats()
            }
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
        let count = min(8, suggestions.count)
        guard count > 0, model.text.isEmpty else { return }
        let next = (model.selection ?? (delta > 0 ? -1 : count)) + delta
        model.selection = min(max(next, 0), count - 1)
    }

    private func submit() {
        if model.text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let i = model.selection, suggestions.indices.contains(i) { start(suggestions[i]) }
            return
        }
        if controller.submit(model.text) != nil {
            close()
        } else {
            model.showError = true
            withAnimation(.default) { model.shake += 1 }
        }
    }

    private func start(_ suggestion: Suggestion) {
        let input = suggestion.kind == .preset && !suggestion.title.isEmpty && suggestion.title != suggestion.input
            ? suggestion.input + " " + suggestion.title : suggestion.input
        if controller.submit(input, tint: suggestion.tint, sound: suggestion.sound) != nil { close() }
    }
}

/// 팝오버의 타이머 한 줄: 작은 링 · 이름 · 남은 시간 · 버튼
private struct TimerRow: View {
    let item: TimerItem
    let controller: TimerController
    let settings: AppSettings
    let large: Bool
    let pinned: Bool
    let present: () -> Void
    @State private var hovering = false

    var body: some View {
        let p = TimerPresentation(item: item, controller: controller, settings: settings, menuBar: true)
        let color = p.tone.color(settings, tint: p.tint)
        HStack(alignment: .center, spacing: 8) {
            if !large {
                ZStack {
                    Circle().stroke(color.opacity(0.18), lineWidth: 2.5)
                    Circle().trim(from: 0, to: p.isStopwatch ? p.progress : p.remainingFraction)
                        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: p.progress)
                }
                .frame(width: 16, height: 16)
                .modifier(Blink(on: p.blinking))
            }
            VStack(alignment: .leading, spacing: 0) {
                if let label = [p.name, p.stepLabel].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                    Text(label)
                        .font(.system(size: large ? 11 : 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                TimerDigits(presentation: p, settings: settings, size: large ? 34 : 17, onGlass: false, hasGraphic: !large)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.tertiary) }
            if hovering || large {
                if let session = item.session {
                    if session.isStopwatch && session.isRunning {
                        icon("flag", "Lap") { controller.lap(item.id) }
                    }
                    if session.isFinished {
                        icon("arrow.counterclockwise", "Restart") { controller.restart(item.id) }
                    } else {
                        icon(session.isPaused ? "play.fill" : "pause.fill", session.isPaused ? "Resume" : "Pause") {
                            controller.togglePause(item.id)
                        }
                    }
                }
                if item.session?.isAtStart != true {
                    icon("stop.fill", "Stop") { controller.stop(item.id) }
                }
                icon("trash", "Delete") { controller.delete(item.id) }
            }
        }
        .padding(.horizontal, large ? 0 : 6)
        .padding(.vertical, large ? 0 : 3)
        .background(hovering && !large ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            if controller.alarming.contains(item.id) { controller.acknowledge(item.id) }
        }
        .contextMenu {
            Button(pinned ? "Unpin from Menu Bar" : "Pin to Menu Bar") { controller.togglePin(item.id) }
            Button("Restart") { controller.restart(item.id) }
            Button("+1 min") { controller.adjust(item.id, by: 60) }
            Button("+5 min") { controller.adjust(item.id, by: 300) }
            Button("Presentation Mode", action: present)
            Divider()
            if item.session?.isAtStart != true {
                Button("Stop") { controller.stop(item.id) }
            }
            Button("Delete", role: .destructive) { controller.delete(item.id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(p.accessibilityLabel)
    }

    private func icon(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

private struct SuggestionRow: View {
    let suggestion: Suggestion
    let isSelected: Bool
    let start: () -> Void
    let toggleFavorite: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    private var symbol: String {
        switch suggestion.kind {
        case .preset: "square.grid.2x2"
        case .favorite: "star.fill"
        case .recent: "clock.arrow.circlepath"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(suggestion.tint.flatMap(AccentChoice.init(rawValue:)).map { AnyShapeStyle($0.color) }
                                 ?? (suggestion.kind == .favorite ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary)))
                .frame(width: 16)
            Text(suggestion.title)
                .font(.system(size: 13).monospacedDigit())
                .lineLimit(1)
            if suggestion.kind == .preset && suggestion.title != suggestion.input {
                Text(suggestion.input)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer()
            if hovering && suggestion.kind != .preset {
                Button(action: toggleFavorite) {
                    Image(systemName: suggestion.kind == .favorite ? "star.slash" : "star")
                }
                .buttonStyle(.borderless)
                .help(suggestion.kind == .favorite ? Text("Remove from Favorites") : Text("Add to Favorites"))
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
            if suggestion.kind != .preset {
                Button(suggestion.kind == .favorite ? "Remove from Favorites" : "Add to Favorites", action: toggleFavorite)
                if suggestion.kind == .recent { Button("Remove from Recents", action: remove) }
            }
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
