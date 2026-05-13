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

// チタンプレートの領域（暗い部分、RGBが一定以下でアルファが不透明な部分）を検出
// AppKitの座標系は左下が(0,0)

var minX = width
var maxX = 0
var minY = height
var maxY = 0

for y in 0..<height {
    for x in 0..<width {
        let color = bitmap.colorAt(x: x, y: y) ?? NSColor.clear
        let r = color.redComponent * 255
        let g = color.greenComponent * 255
        let b = color.blueComponent * 255
        let a = color.alphaComponent
        
        // 暗いピクセル（チタンプレート）
        // 白のプレート（RGB > 240）や、完全透明部分（a < 0.1）を除外
        if a > 0.5 && (r < 200 || g < 200 || b < 200) {
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

print("--- Camera Unit Bounding Box ---")
print("Min X (Left): \(minX)")
print("Max X (Right): \(maxX)")
print("Min Y (Bottom): \(minY)")
print("Max Y (Top): \(maxY)")

let boundingWidth = maxX - minX
let boundingHeight = maxY - minY
print("Width: \(boundingWidth), Height: \(boundingHeight)")

// 1:1の正方形に調整するため、中心を基準に正方形のクロップ領域を計算
let centerX = minX + boundingWidth / 2
let centerY = minY + boundingHeight / 2
let cropSide = min(boundingWidth, boundingHeight)

let finalCropX = centerX - cropSide / 2
let finalCropY = centerY - cropSide / 2

print("\n--- Proposed 1:1 Crop Box ---")
print("Crop X: \(finalCropX), Y: \(finalCropY), Width: \(cropSide), Height: \(cropSide)")
