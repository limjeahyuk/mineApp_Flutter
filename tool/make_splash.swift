// 스플래시 이미지 생성: 앱 아이콘(둥근 모서리) + "지뢰찾기 아레나".
// 앱 아이콘을 바꾸면 저장소 루트에서 다시 실행: swift tool/make_splash.swift
import SwiftUI

let icon = NSImage(contentsOfFile:
    "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png")!

/// 가운데 지름 192 원 안에 다 들어가야 한다(Android 12+ 스플래시가 원 밖을 잘라냄).
struct Splash: View {
    let k: CGFloat
    let canvas: CGFloat
    var body: some View {
        VStack(spacing: 14 * k) {
            Image(nsImage: icon).resizable().interpolation(.high)
                .frame(width: 92 * k, height: 92 * k)
                .clipShape(RoundedRectangle(cornerRadius: 92 * 0.2237 * k, style: .continuous))
            Text("지뢰찾기 아레나")
                .font(.system(size: 20 * k, weight: .bold))
                .foregroundColor(.white)
                .fixedSize()
        }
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
                  k: 1.3, canvas: 240, scale: s)
    }
    // 288dp = Android 12+ 스플래시 아이콘 규격. 11 이하도 같은 이미지를 가운데에 그린다.
    for (dpi, s) in [("mdpi", 1.0), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)] {
        try write("android/app/src/main/res/drawable-\(dpi)/splash_logo.png",
                  k: 1, canvas: 288, scale: s)
    }
}
