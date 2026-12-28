// 스플래시 이미지 생성: 앱 아이콘의 지뢰(사각 틀 없이) + "지뢰찾기 아레나". 배경은 투명.
// 배경색은 LaunchScreen.storyboard와 Android values/colors.xml에 있다(#161616).
// 아이콘의 남색 지뢰는 어두운 배경에 묻혀서 밝은 테두리를 두른다.
// 고친 뒤 저장소 루트에서 실행: swift tool/make_splash.swift
import SwiftUI

func rgb(_ v: UInt32) -> Color {
    Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
}

/// 앱 아이콘의 지뢰. 좌표는 아이콘 1024px 기준, 원점은 몸통 중심(몸통 반지름 230).
func drawMine(_ context: GraphicsContext, center: CGPoint, radius: CGFloat) {
    var g = context
    g.translateBy(x: center.x, y: center.y)
    g.scaleBy(x: radius / 230, y: radius / 230)
    let navy = GraphicsContext.Shading.color(rgb(0x0A142B))
    let line = GraphicsContext.Shading.color(rgb(0xE8E8EC))
    func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: GraphicsContext.Shading) {
        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: c)
    }
    var fuse = Path()
    fuse.move(to: CGPoint(x: 70, y: -205))
    fuse.addLine(to: CGPoint(x: 166, y: -306))
    // 같은 모양을 11만큼 크게 밝은 색으로 먼저 깔고(테두리) 그 위에 남색을 그린다.
    for (edge, color) in [(CGFloat(11), line), (0, navy)] {
        for i in 0..<8 {
            var h = g
            h.rotate(by: .degrees(Double(i) * 45))
            h.fill(Path(roundedRect: CGRect(x: -28, y: -330, width: 56, height: 85).insetBy(dx: -edge, dy: -edge),
                        cornerRadius: 28 + edge), with: color)
        }
        g.stroke(fuse, with: color, lineWidth: 40 + 2 * edge)
        circle(0, 0, 230 + edge, color)
    }
    circle(166, -306, 55, .color(rgb(0xFF8C2E)))
    circle(166, -306, 28, .color(rgb(0xF7E060)))
    circle(-82, -102, 47, .color(rgb(0xDADCE0)))
}

/// 가운데 지름 192 원 안에 다 들어가야 한다(Android 12+ 스플래시가 원 밖을 잘라냄).
struct Splash: View {
    let k: CGFloat
    let canvas: CGFloat
    var body: some View {
        VStack(spacing: 18 * k) {
            Canvas { g, _ in drawMine(g, center: CGPoint(x: 58 * k, y: 60 * k), radius: 38 * k) }
                .frame(width: 116 * k, height: 117 * k)
            Text("지뢰찾기 아레나")
                .font(.system(size: 21 * k, weight: .bold))
                .foregroundColor(.white)
                .fixedSize()
        }
        .offset(y: -7 * k) // 폭이 넓은 글자가 원 아래쪽에 걸리지 않게 조금 올린다
        .frame(width: canvas, height: canvas)
    }
}

@MainActor func write(_ path: String, k: CGFloat, canvas: CGFloat, scale: CGFloat) throws {
    let r = ImageRenderer(content: Splash(k: k, canvas: canvas))
    r.scale = scale
    let png = NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!
    try FileManager.default.createDirectory(
        atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try png.write(to: URL(fileURLWithPath: path))
}

try MainActor.assumeIsolated {
    for (suffix, s) in [("", 1.0), ("@2x", 2), ("@3x", 3)] {
        try write("ios/Runner/Assets.xcassets/SplashLogo.imageset/SplashLogo\(suffix).png",
                  k: 1.45, canvas: 280, scale: s)
    }
    // 288dp = Android 12+ 스플래시 아이콘 규격. 11 이하도 같은 이미지를 가운데에 그린다.
    for (dpi, s) in [("mdpi", 1.0), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)] {
        try write("android/app/src/main/res/drawable-\(dpi)/splash_logo.png",
                  k: 1, canvas: 288, scale: s)
    }
}
