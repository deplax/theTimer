import AppKit
import TimerCore

/// 메뉴바 우클릭과 플로팅 창 우클릭이 함께 쓰는 메뉴.
/// AppKit 메뉴라서 열린 순간의 상태로 고정된다. 타이머가 도는 동안 메뉴가 계속 바뀌어 누르기 힘들던 문제를 막는다.
enum TimerMenu {
    enum Context {
        case menuBar
        case floating(FloatingGroup)

        var group: FloatingGroup? {
            if case .floating(let g) = self { g } else { nil }
        }
    }

    static func build(_ context: Context, controller: TimerController, settings: AppSettings,
                      windows: WindowCoordinator) -> NSMenu {
        let menu = NSMenu()
        let group = context.group

        // 타이머 동작
        if let group {
            if let item = controller.item(group.currentID) {
                addActions(for: item, to: menu, controller: controller, windows: windows, inline: true)
                menu.addItem(.separator())
            }
            let new = item(String(localized: "New Timer…"), symbol: "plus.circle") { group.ui.inputRequests += 1 }
            new.keyEquivalent = "n"
            new.keyEquivalentModifierMask = .command
            menu.addItem(new)
            if group.timerIDs.count > 1 {
                menu.addItem(item(String(localized: "Move to New Window"), symbol: "rectangle.on.rectangle") {
                    windows.detachCurrent(group)
                })
            }
            if windows.groups.count > 1 {
                menu.addItem(item(String(localized: "Merge All Windows"), symbol: "rectangle.stack") {
                    windows.mergeAll(into: group)
                })
            }
            menu.addItem(.separator())
        } else if controller.items.count == 1, let only = controller.items.first {
            addActions(for: only, to: menu, controller: controller, windows: windows, inline: true)
            menu.addItem(.separator())
        } else if controller.items.count > 1 {
            for timer in controller.items.reversed() {
                let p = TimerPresentation(item: timer, controller: controller, settings: settings, menuBar: true)
                let sub = NSMenu()
                addActions(for: timer, to: sub, controller: controller, windows: windows, inline: false)
                let title = [p.name, p.text].compactMap { $0 }.joined(separator: "  ")
                let entry = submenu(title, symbol: timer.session?.isPaused == true ? "pause.circle" : "timer", sub)
                if controller.pinnedID == timer.id { entry.state = .on }
                menu.addItem(entry)
            }
            menu.addItem(item(String(localized: "Delete All"), symbol: "trash") { controller.deleteAll() })
            menu.addItem(.separator())
        }

        // 프리셋
        if !settings.presets.isEmpty {
            let presets = NSMenu()
            for preset in settings.presets {
                let title = preset.name.isEmpty ? preset.input : "\(preset.name)  \(preset.input)"
                presets.addItem(item(title, symbol: nil) {
                    let input = preset.name.isEmpty ? preset.input : preset.input + " " + preset.name
                    if let id = controller.submit(input, tint: preset.tint, sound: preset.sound), let group {
                        windows.place(id, in: group)
                    }
                })
            }
            menu.addItem(submenu(String(localized: "Start Preset"), symbol: "square.grid.2x2", presets))
        }
        let mute = item(String(localized: "Mute Sounds"), symbol: "speaker.slash") { settings.muted.toggle() }
        mute.state = settings.muted ? .on : .off
        menu.addItem(mute)
        menu.addItem(.separator())

        // 모양: 숫자 대신 링·파이·막대·물
        let floatingEnabled = settings.showFloatingWindow || group != nil
        let style = NSMenu()
        for visual in VisualStyle.allCases {
            let entry = item(String(localized: visual.title), symbol: visual.symbol) { settings.visualStyle = visual }
            entry.state = settings.visualStyle == visual ? .on : .off
            style.addItem(entry)
        }
        style.addItem(.separator())
        let withDigits = item(String(localized: "Show small numbers too"), symbol: nil) {
            settings.showDigitsWithVisual.toggle()
        }
        withDigits.state = settings.showDigitsWithVisual ? .on : .off
        withDigits.isEnabled = settings.visualStyle.canShowSmallDigits
        style.addItem(withDigits)
        let styleItem = submenu(String(localized: "Style"), symbol: settings.visualStyle.symbol, style)
        styleItem.isEnabled = floatingEnabled
        menu.addItem(styleItem)

        menu.addItem(submenu(String(localized: "Display"), symbol: "textformat.123", formatMenu(settings)))
        menu.addItem(.separator())

        if group == nil {
            menu.addItem(item(settings.showFloatingWindow ? String(localized: "Hide Floating Timer")
                                                          : String(localized: "Show Floating Timer"),
                              symbol: "macwindow") { windows.toggleFloating() })
            if settings.showFloatingWindow && windows.groups.contains(where: { $0.timerIDs.count > 1 }) {
                menu.addItem(item(String(localized: "Separate All Windows"), symbol: "rectangle.on.rectangle") {
                    windows.separateAll()
                })
            }
            if settings.showFloatingWindow && windows.groups.count > 1, let first = windows.groups.first {
                menu.addItem(item(String(localized: "Merge All Windows"), symbol: "rectangle.stack") {
                    windows.mergeAll(into: first)
                })
            }
        }
        let pin = item(String(localized: "Keep on Top"), symbol: "pin") { settings.alwaysOnTop.toggle() }
        pin.state = settings.alwaysOnTop ? .on : .off
        pin.isEnabled = floatingEnabled
        menu.addItem(pin)

        // 배경 진하기·글자 크기: 메뉴 안에서 바로 끄는 슬라이더
        if floatingEnabled {
            menu.addItem(.separator())
            menu.addItem(MenuSlider.item(title: String(localized: "Background"), low: "circle.dotted", high: "circle.fill",
                                         range: 0...1, value: settings.backgroundStrength) {
                settings.backgroundStrength = $0
            })
            menu.addItem(MenuSlider.item(title: String(localized: "Text Size"), low: "textformat.size.smaller",
                                         high: "textformat.size.larger", range: 0.7...1.3, value: settings.textScale) {
                settings.textScale = $0
            })
            menu.addItem(.separator())
        }

        if let group {
            let size = NSMenu()
            size.addItem(item(String(localized: "Small"), symbol: nil) { windows.resize(group, height: 64) })
            size.addItem(item(String(localized: "Medium"), symbol: nil) { windows.resize(group, height: 110) })
            size.addItem(item(String(localized: "Large"), symbol: nil) { windows.resize(group, height: 200) })
            menu.addItem(submenu(String(localized: "Size"), symbol: "arrow.up.left.and.arrow.down.right", size))
        }

        let themes = NSMenu()
        for theme in ThemeKind.allCases {
            let entry = item(String(localized: theme.title), symbol: nil) { settings.theme = theme }
            entry.state = settings.theme == theme ? .on : .off
            themes.addItem(entry)
        }
        menu.addItem(submenu(String(localized: "Theme"), symbol: "paintpalette", themes))
        menu.addItem(.separator())

        menu.addItem(item(String(localized: "History…"), symbol: "chart.bar") { windows.showStats() })
        let prefs = item(String(localized: "Settings…"), symbol: "gearshape") { windows.showSettings() }
        prefs.keyEquivalent = ","
        menu.addItem(prefs)
        if group == nil {
            let quit = item(String(localized: "Quit The Timer"), symbol: nil) { NSApp.terminate(nil) }
            quit.keyEquivalent = "q"
            menu.addItem(quit)
        } else {
            let hide = item(String(localized: "Hide Floating Timer"), symbol: "eye.slash") { windows.toggleFloating() }
            hide.keyEquivalent = "w"
            menu.addItem(hide)
        }
        return menu
    }

    /// 표시 형식: 조합 프리셋 + 꾸밈. 초가 움직이는 게 거슬릴 때 바로 바꿀 수 있게.
    static func formatMenu(_ settings: AppSettings) -> NSMenu {
        let format = NSMenu()
        let now = settings.timeFormat
        for preset in TimeFormat.presets {
            let sample = TimeFormatter.countdown(3930.25, format: {
                var f = preset.format
                f.padLeading = now.padLeading
                f.unitLabels = now.unitLabels
                return f
            }())
            let entry = item("\(String(localized: preset.title))   \(sample)", symbol: nil) {
                var f = preset.format
                f.padLeading = settings.timeFormat.padLeading
                f.unitLabels = settings.timeFormat.unitLabels
                f.hideZeroLeading = settings.timeFormat.hideZeroLeading
                settings.timeFormat = f
            }
            entry.state = now.sameUnits(as: preset.format) ? .on : .off
            format.addItem(entry)
        }
        format.addItem(.separator())
        let follow = item(String(localized: "Smaller Unit Near the End (1′ → 59″)"), symbol: nil) {
            settings.timeFormat.followUnits.toggle()
        }
        follow.state = now.followUnits ? .on : .off
        follow.isEnabled = now.smallest > .seconds
        format.addItem(follow)
        let pad = item(String(localized: "Leading Zero (01:00)"), symbol: nil) { settings.timeFormat.padLeading.toggle() }
        pad.state = now.padLeading ? .on : .off
        format.addItem(pad)
        let labels = item(String(localized: "Unit Letters (1h 05m)"), symbol: nil) { settings.timeFormat.unitLabels.toggle() }
        labels.state = now.unitLabels ? .on : .off
        format.addItem(labels)
        let blink = item(String(localized: "Blink colon every second"), symbol: nil) { settings.blinkColon.toggle() }
        blink.state = settings.blinkColon ? .on : .off
        blink.isEnabled = now.smallest == .seconds && now.largest > .seconds && !now.unitLabels
        format.addItem(blink)
        let color = item(String(localized: "Color by Time Left"), symbol: nil) { settings.colorByTimeLeft.toggle() }
        color.state = settings.colorByTimeLeft ? .on : .off
        format.addItem(color)
        return format
    }

    /// 타이머 하나의 동작. inline이면 메뉴 맨 위에, 아니면 그 타이머의 하위 메뉴에.
    private static func addActions(for timer: TimerItem, to menu: NSMenu, controller: TimerController,
                                   windows: WindowCoordinator, inline: Bool) {
        guard let session = timer.session else { return }
        let id = timer.id
        if session.isFinished {
            menu.addItem(item(String(localized: "Restart"), symbol: "arrow.counterclockwise") { controller.restart(id) })
        } else {
            menu.addItem(item(session.isPaused ? String(localized: "Resume") : String(localized: "Pause"),
                              symbol: session.isPaused ? "play" : "pause") { controller.togglePause(id) })
        }
        if session.isStopwatch {
            let lap = item(String(localized: "Lap"), symbol: "flag") { controller.lap(id) }
            lap.isEnabled = session.isRunning
            menu.addItem(lap)
        } else {
            menu.addItem(item(String(localized: "Add 1 Minute"), symbol: "plus") { controller.adjust(id, by: 60) })
            menu.addItem(item(String(localized: "Add 5 Minutes"), symbol: "plus") { controller.adjust(id, by: 300) })
        }
        if session.plan != nil && !session.isFinished {
            menu.addItem(item(String(localized: "Skip Step"), symbol: "forward.end") { controller.skipStep(id) })
        }
        if !session.isFinished && !inline {
            menu.addItem(item(String(localized: "Restart"), symbol: "arrow.counterclockwise") { controller.restart(id) })
        }
        if controller.items.count > 1 {
            let pin = item(String(localized: "Pin to Menu Bar"), symbol: "pin") { controller.togglePin(id) }
            pin.state = controller.pinnedID == id ? .on : .off
            menu.addItem(pin)
        }
        menu.addItem(item(String(localized: "Presentation Mode"), symbol: "rectangle.inset.filled") { windows.present(id) })
        if !session.isAtStart {
            menu.addItem(item(String(localized: "Stop"), symbol: "stop") { controller.stop(id) })
        }
        menu.addItem(item(String(localized: "Delete"), symbol: "trash") { controller.delete(id) })
    }

    private static func item(_ title: String, symbol: String?, action: @escaping @MainActor () -> Void) -> NSMenuItem {
        let target = MenuAction(action)
        let entry = NSMenuItem(title: title, action: #selector(MenuAction.fire), keyEquivalent: "")
        entry.target = target
        entry.representedObject = target
        if let symbol { entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return entry
    }

    private static func submenu(_ title: String, symbol: String?, _ menu: NSMenu) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let symbol { entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        entry.submenu = menu
        return entry
    }
}

/// 메뉴 항목의 동작을 클로저로 건다. 항목이 이 객체를 붙잡고(representedObject) 있으므로 함께 해제된다.
final class MenuAction: NSObject {
    private let handler: @MainActor () -> Void
    init(_ handler: @escaping @MainActor () -> Void) { self.handler = handler }
    @objc func fire() { handler() }
}

/// 메뉴 안의 슬라이더 한 줄: 제목, 작은 아이콘 — 슬라이더 — 큰 아이콘. 끄는 동안 바로 반영된다.
final class MenuSlider: NSView {
    private let onChange: (Double) -> Void

    static func item(title: String, low: String, high: String, range: ClosedRange<Double>, value: Double,
                     onChange: @escaping (Double) -> Void) -> NSMenuItem {
        let entry = NSMenuItem()
        entry.view = MenuSlider(title: title, low: low, high: high, range: range, value: value, onChange: onChange)
        return entry
    }

    private init(title: String, low: String, high: String, range: ClosedRange<Double>, value: Double,
                 onChange: @escaping (Double) -> Void) {
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: 240, height: 46))
        let label = NSTextField(labelWithString: title)
        label.font = .menuFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        // NSSlider는 macOS 26에서 SwiftUI로 그려져 메뉴 안에서는 끌리지 않는다. 직접 그리고 직접 끈다.
        let slider = TrackSlider(value: value, range: range, onChange: onChange)
        let lowIcon = NSImageView(image: NSImage(systemSymbolName: low, accessibilityDescription: nil) ?? NSImage())
        let highIcon = NSImageView(image: NSImage(systemSymbolName: high, accessibilityDescription: nil) ?? NSImage())
        for icon in [lowIcon, highIcon] {
            icon.contentTintColor = .secondaryLabelColor
            icon.symbolConfiguration = .init(pointSize: 11, weight: .regular)
        }
        slider.setAccessibilityLabel(title)
        let row = NSStackView(views: [lowIcon, slider, highIcon])
        row.spacing = 6
        let column = NSStackView(views: [label, row])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 2
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            column.centerYAnchor.constraint(equalTo: centerYAnchor),
            row.widthAnchor.constraint(equalTo: column.widthAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

}

/// 메뉴 안에서도 끌리는 작은 슬라이더. 마우스를 누른 뒤 놓을 때까지 직접 따라간다.
final class TrackSlider: NSView {
    private var value: Double
    private let range: ClosedRange<Double>
    private let onChange: (Double) -> Void

    init(value: Double, range: ClosedRange<Double>, onChange: @escaping (Double) -> Void) {
        self.value = min(range.upperBound, max(range.lowerBound, value))
        self.range = range
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: 160, height: 18))
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 18) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var knob: CGFloat { 14 }
    private var fraction: CGFloat {
        CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSRect(x: knob / 2, y: bounds.midY - 2, width: bounds.width - knob, height: 4)
        NSColor.tertiaryLabelColor.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        var filled = track
        filled.size.width = track.width * fraction
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: filled, xRadius: 2, yRadius: 2).fill()
        let x = track.minX + track.width * fraction - knob / 2
        let knobRect = NSRect(x: x, y: bounds.midY - knob / 2, width: knob, height: knob)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = .black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knobRect).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        update(event)
        // 메뉴가 이벤트를 가져가지 않게 놓을 때까지 여기서 직접 받는다.
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            update(next)
            if next.type == .leftMouseUp { break }
        }
    }

    private func update(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let width = max(1, bounds.width - knob)
        let f = Double(min(1, max(0, (point.x - knob / 2) / width)))
        value = range.lowerBound + f * (range.upperBound - range.lowerBound)
        setAccessibilityValue(value)
        needsDisplay = true
        onChange(value)
    }
}
