import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
    override func awakeFromNib() {
        super.awakeFromNib()

        // 설정: 투명 효과 적용
        self.isOpaque = false
        self.backgroundColor = NSColor.clear
        self.hasShadow = true
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]

        // Visual Effect View 설정
        let visualEffectView = NSVisualEffectView()
        visualEffectView.material = .hudWindow  // 더 투명한 효과를 위해 hudWindow 사용
        visualEffectView.state = .active  // 항상 활성 상태 유지
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.wantsLayer = true
        visualEffectView.translatesAutoresizingMaskIntoConstraints = false
        visualEffectView.layer?.cornerRadius = 10  // 모서리를 둥글게 처리

        // Initialize Flutter view controller
        let flutterViewController = FlutterViewController()
        let windowFrame = self.frame

        // 컨텐트 뷰 설정 - view는 Optional이 아니므로 직접 접근
        let contentView = flutterViewController.view
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.clear.cgColor

        // 비주얼 이펙트 뷰를 서브뷰로 추가
        contentView.addSubview(visualEffectView, positioned: .below, relativeTo: nil)

        // 비주얼 이펙트 뷰가 컨텐트 뷰 전체를 채우도록 제약 설정
        NSLayoutConstraint.activate([
            visualEffectView.topAnchor.constraint(equalTo: contentView.topAnchor),
            visualEffectView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        self.contentViewController = flutterViewController
        // Enable keyboard input by setting Flutter view as first responder
        self.makeFirstResponder(flutterViewController.view)
        self.setFrame(windowFrame, display: true)

        // 비활성화 상태에서도 블러 효과 유지 설정
        self.ignoresMouseEvents = false
        self.acceptsMouseMovedEvents = true

        RegisterGeneratedPlugins(registry: flutterViewController)
    }

    override var canBecomeKey: Bool {
        return true
    }

    override var canBecomeMain: Bool {
        return true
    }

    // 창이 비활성화되어도 시각적 효과 유지
    override func resignMain() {
        super.resignMain()
        guard let contentView = contentViewController?.view else { return }

        for subview in contentView.subviews {
            if let visualEffectView = subview as? NSVisualEffectView {
                visualEffectView.state = .active
            }
        }
    }

    override func resignKey() {
        super.resignKey()
        guard let contentView = contentViewController?.view else { return }

        for subview in contentView.subviews {
            if let visualEffectView = subview as? NSVisualEffectView {
                visualEffectView.state = .active
            }
        }
    }
}
