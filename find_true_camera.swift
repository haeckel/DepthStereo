import Foundation
import AppKit

let workspaceDir = "/Users/okano/Desktop/DEV/SplatStereo"
let sourcePath = "\(workspaceDir)/SHARP/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png"

guard let image = NSImage(contentsOfFile: sourcePath),
      let tiffData = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData) else {
    print("Error: Could not load image.")
    exit(1)
}

let width = bitmap.pixelsWide
let height = bitmap.pixelsHigh

var minX = width
var maxX = 0
var minY = height
var maxY = 0

print("Scanning for true titanium camera body...")
for y in 0..<height {
    for x in 0..<width {
        if let color = bitmap.colorAt(x: x, y: y) {
            let r = color.redComponent * 255
            let g = color.greenComponent * 255
            let b = color.blueComponent * 255
            let a = color.alphaComponent
            
            // 透過部分は除外
            if a < 0.1 { continue }
            
            // 四隅などの完全な黒（背景外側）は除外
            if r < 10 && g < 10 && b < 10 { continue }
            
            // 白いお盆プレートは除外（RGBがすべて200以上）
            if r >= 200 && g >= 200 && b >= 200 { continue }
            
            // 暗いチタンメタルボディ部分（グレー〜ブルー）
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

print("--- Detected Titanium Camera Body Bounds ---")
print("Min X (Left):   \(minX)")
print("Max X (Right):  \(maxX)")
print("Min Y (Bottom): \(minY)")
print("Max Y (Top):    \(maxY)")

let bodyWidth = maxX - minX
let bodyHeight = maxY - minY
print("Width: \(bodyWidth), Height: \(bodyHeight)")

// 1:1にクロップするための中心座標と一辺の長さを算出
let centerX = minX + bodyWidth / 2
let centerY = minY + bodyHeight / 2

// 上下の白いお盆（余白）を完全に切り落とすため、
// 一辺の長さは、検出されたカメラボディの「高さ（bodyHeight）」に完全に合わせます！
// （幅は左右に少し余裕があるはずなので、高さに合わせることで上下を完全にカツカツまで切り取れます）
let side = bodyHeight

let cropX = centerX - side / 2
let cropY = centerY - side / 2

print("\n--- Proposed 1:1 Crop Box to remove white margins ---")
print("Crop Rect: NSRect(x: \(cropX), y: \(cropY), width: \(side), height: \(side))")
