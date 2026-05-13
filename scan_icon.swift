import Foundation
import AppKit

let workspaceDir = "/Users/okano/Desktop/DEV/SplatStereo"
let sourcePath = "\(workspaceDir)/SHARP/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png"

guard let image = NSImage(contentsOfFile: sourcePath),
      let tiffData = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData) else {
    print("Error: Could not load image as bitmap.")
    exit(1)
}

let width = bitmap.pixelsWide
let height = bitmap.pixelsHigh
print("Image Dimensions: \(width) x \(height)")

// 上から下へ、10ピクセル刻みで各行のピクセル色をサンプリング
for y in stride(from: height - 1, through: 0, by: -10) {
    // 中央縦ライン近辺（X: width/2）からサンプリング
    let x = width / 2
    if let color = bitmap.colorAt(x: x, y: y) {
        let r = Int(color.redComponent * 255)
        let g = Int(color.greenComponent * 255)
        let b = Int(color.blueComponent * 255)
        let a = color.alphaComponent
        print(String(format: "Y: %4d | R: %3d, G: %3d, B: %3d, A: %.2f", y, r, g, b, a))
    }
}
