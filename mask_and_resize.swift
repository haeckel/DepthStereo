import Foundation
import AppKit
import CoreGraphics

// 引数の取得
let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    print("Usage: swift mask_and_resize.swift <input_path> <output_path>")
    exit(1)
}

let inputPath = arguments[1]
let outputPath = arguments[2]

guard let image = NSImage(contentsOfFile: inputPath) else {
    print("Error: Could not load image from \(inputPath)")
    exit(1)
}

// 1024x1024の透明な画像を作成
let canvasSize = NSSize(width: 1024, height: 1024)
let outputImage = NSImage(size: canvasSize, flipped: false) { rect in
    // 描画用のコンテキストを取得
    guard let context = NSGraphicsContext.current?.cgContext else {
        return false
    }
    
    // 背景をクリア（透明）にする
    context.clear(rect)
    
    // macOS標準のアイコン本体サイズ（約824x824、中央配置）
    // これにより、他のシステムアプリアイコンと完全にサイズ感が並びます。
    let iconSize: CGFloat = 824
    let originX = (canvasSize.width - iconSize) / 2 // 100
    let originY = (canvasSize.height - iconSize) / 2 // 100
    let iconRect = CGRect(x: originX, y: originY, width: iconSize, height: iconSize)
    
    // 角丸パスの作成
    // macOS Big Sur以降の標準アイコンの角丸比率（1024px中、本体824px、コーナー半径約184px）
    let cornerRadius: CGFloat = 184
    let path = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    
    // パスをクリッピングマスクとして設定
    context.addPath(path)
    context.clip()
    
    // 元の画像をクリッピング領域（角丸四角形）にぴったり描画
    // これにより、元画像の外側の「白い余白」は完全にカットされ、角の丸い部分以外は100%透過になります。
    image.draw(in: iconRect, from: NSRect(x: 0, y: 0, width: image.size.width, height: image.size.height), operation: .sourceOver, fraction: 1.0)
    
    return true
}

// PNGとして保存
guard let tiffData = outputImage.tiffRepresentation,
      let bitmapRep = NSBitmapImageRep(data: tiffData),
      let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
    print("Error: Could not generate PNG data")
    exit(1)
}

do {
    try pngData.write(to: URL(fileURLWithPath: outputPath))
    print("Success: Transparent icon saved to \(outputPath)")
} catch {
    print("Error: Could not write to output path: \(error)")
    exit(1)
}
