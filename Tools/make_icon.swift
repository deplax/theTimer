// 앱 아이콘 생성: swift Tools/make_icon.swift <출력폴더>
// 짙은 흑연색 둥근 사각형 위에 남은 시간을 뜻하는 고리 하나. macOS 아이콘 격자(1024 캔버스, 824 본체)를 따른다.
import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        let body: CGFloat = 824
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.20, green: 0.21, blue: 0.24),
                                              Color(red: 0.06, green: 0.065, blue: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    // 위쪽이 살짝 밝은 유리 가장자리
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.04), .white.opacity(0.10)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 3)
                }
                .overlay {
                    // 위쪽 은은한 광택
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(RadialGradient(colors: [.white.opacity(0.10), .clear], center: .top,
                                             startRadius: 0, endRadius: 560))
                }
                .frame(width: body, height: body)
                .shadow(color: .black.opacity(0.35), radius: 22, y: 12)

            // 고리: 바탕 트랙 + 남은 시간(12시부터 시계 방향)
            Circle()
                .stroke(.white.opacity(0.09), lineWidth: 62)
                .frame(width: 500, height: 500)
            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(LinearGradient(colors: [.white, Color(white: 0.80)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 62, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 500, height: 500)
                .shadow(color: .white.opacity(0.22), radius: 18)
        }
        .frame(width: 1024, height: 1024)
    }
}

let out = CommandLine.arguments.dropFirst().first ?? "."
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: out).appendingPathComponent("icon_1024.png"))
    print("ok")
}
// 크기별 파일:
//   D=TheTimer/Resources/Assets.xcassets/AppIcon.appiconset
//   swift Tools/make_icon.swift /tmp && for n in 16 32 64 128 256 512; do sips -Z $n /tmp/icon_1024.png --out $D/app_icon_$n.png; done; cp /tmp/icon_1024.png $D/app_icon_1024.png
