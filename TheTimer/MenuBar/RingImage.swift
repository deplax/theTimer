import AppKit

/// 메뉴바의 "진행률 링" 모드에 쓰는 16pt 템플릿 이미지. 남은 부분을 12시부터 시계 방향으로 그린다.
enum RingImage {
    static func make(progress: Double, faded: Bool) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let lineWidth: CGFloat = 2
            let inset = rect.insetBy(dx: lineWidth / 2 + 1, dy: lineWidth / 2 + 1)
            let center = NSPoint(x: inset.midX, y: inset.midY)
            let radius = inset.width / 2
            let alpha: CGFloat = faded ? 0.25 : 1

            let track = NSBezierPath(ovalIn: inset)
            track.lineWidth = lineWidth
            NSColor.black.withAlphaComponent(0.25 * alpha).setStroke()
            track.stroke()

            let remaining = max(0, min(1, 1 - progress))
            guard remaining > 0 else { return true }
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: 90,
                          endAngle: 90 - 360 * remaining, clockwise: true)
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            NSColor.black.withAlphaComponent(alpha).setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// 부채꼴: 남은 만큼 12시부터 채운 원
    static func pie(progress: Double, faded: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let inset = rect.insetBy(dx: 2, dy: 2)
            let center = NSPoint(x: inset.midX, y: inset.midY)
            let alpha: CGFloat = faded ? 0.25 : 1
            let outline = NSBezierPath(ovalIn: inset)
            outline.lineWidth = 1.2
            NSColor.black.withAlphaComponent(0.6 * alpha).setStroke()
            outline.stroke()
            let remaining = max(0, min(1, 1 - progress))
            guard remaining > 0 else { return true }
            let wedge = NSBezierPath()
            wedge.move(to: center)
            wedge.appendArc(withCenter: center, radius: inset.width / 2 - 1.5, startAngle: 90,
                            endAngle: 90 - 360 * remaining, clockwise: true)
            wedge.close()
            NSColor.black.withAlphaComponent(alpha).setFill()
            wedge.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
