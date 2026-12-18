import SwiftUI

/// 제목줄 없는 창의 가장자리·모서리를 끌어서 크기를 바꾸는 보이지 않는 영역.
/// 마우스를 올리면 커서가 크기 조절 모양으로 바뀐다.
struct ResizeHandles: View {
    /// 끄는 동안 계속 불린다. nil이면 끌기가 끝났다.
    let onResize: (FrameResizePosition?) -> Void

    private let edge: CGFloat = 6
    private let corner: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                handle(.top, width: w - corner * 2, height: edge, x: w / 2, y: edge / 2)
                handle(.bottom, width: w - corner * 2, height: edge, x: w / 2, y: h - edge / 2)
                handle(.leading, width: edge, height: h - corner * 2, x: edge / 2, y: h / 2)
                handle(.trailing, width: edge, height: h - corner * 2, x: w - edge / 2, y: h / 2)
                handle(.topLeading, width: corner, height: corner, x: corner / 2, y: corner / 2)
                handle(.topTrailing, width: corner, height: corner, x: w - corner / 2, y: corner / 2)
                handle(.bottomLeading, width: corner, height: corner, x: corner / 2, y: h - corner / 2)
                handle(.bottomTrailing, width: corner, height: corner, x: w - corner / 2, y: h - corner / 2)
            }
        }
        .accessibilityHidden(true)
    }

    private func handle(_ position: FrameResizePosition, width: CGFloat, height: CGFloat,
                        x: CGFloat, y: CGFloat) -> some View {
        Color.clear
            .frame(width: max(0, width), height: max(0, height))
            .contentShape(Rectangle())
            .pointerStyle(.frameResize(position: position))
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { _ in onResize(position) }
                    .onEnded { _ in onResize(nil) }
            )
            .position(x: x, y: y)
    }
}
