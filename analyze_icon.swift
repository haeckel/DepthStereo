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

// 暗いピクセル（RGB各180未満、かつアルファ値0.9以上）の判定
func isDarkPixel(x: Int, y: Int) -> Bool {
    guard let color = bitmap.colorAt(x: x, y: y) else { return false }
    let r = color.redComponent * 255
    let g = color.greenComponent * 255
    let b = color.blueComponent * 255
    let a = color.alphaComponent
    
    return a > 0.9 && r < 180 && g < 180 && b < 180
}

// 1. 上下方向の境界検出（行をスキャン）
var topY = 0
var bottomY = height - 1

// 上から下へスキャン（Yを減らす）し、1行あたりに暗色ピクセルが50個以上ある最初の行を見つける
for y in stride(from: height - 1, through: 0, by: -1) {
    var darkCount = 0
    for x in 0..<width {
        if isDarkPixel(x: x, y: y) {
            darkCount += 1
        }
    }
    if darkCount >= 50 {
        topY = y
        break
    }
}

// 下から上へスキャン（Yを増やす）し、1行あたりに暗色ピクセルが50個以上ある最初の行を見つける
for y in 0..<height {
    var darkCount = 0
    for x in 0..<width {
        if isDarkPixel(x: x, y: y) {
            darkCount += 1
        }
    }
    if darkCount >= 50 {
        bottomY = y
        break
    }
}

// 2. 左右方向の境界検出（列をスキャン）
var leftX = 0
var rightX = width - 1

// 左から右へスキャン（Xを増やす）し、1列あたりに暗色ピクセルが50個以上ある最初の列を見つける
for x in 0..<width {
    var darkCount = 0
    for y in 0..<height {
        if isDarkPixel(x: x, y: y) {
            darkCount += 1
        }
    }
    if darkCount >= 50 {
        leftX = x
        break
    }
}

// 右から左へスキャン（Xを減らす）し、1列あたりに暗色ピクセルが50個以上ある最初の列を見つける
for x in stride(from: width - 1, through: 0, by: -1) {
    var darkCount = 0
    for y in 0..<height {
        if isDarkPixel(x: x, y: y) {
            darkCount += 1
        }
    }
    if darkCount >= 50 {
        rightX = x
        break
    }
}

print("--- Density Scan Results ---")
print("Camera Unit physical bounds:")
print("Left X: \(leftX)")
print("Right X: \(rightX)")
print("Bottom Y: \(bottomY) (from bottom)")
print("Top Y: \(topY) (from bottom)")

let contentWidth = rightX - leftX
let contentHeight = topY - bottomY
print("Detected Central Body Width: \(contentWidth), Height: \(contentHeight)")

// チタンプレートを1:1の正方形に完全にクロップして
// 上下の「白い背景プレート」を完全にカットする正方形の算出
let centerX = leftX + contentWidth / 2
let centerY = bottomY + contentHeight / 2

// 縦横比を1:1にするため、より長い方を基準（あるいは、上下の白い部分を完全にカットしたいので、
// カメラユニット全体の「高さ（contentHeight）」を基準とする正方形にする）
// カメラユニット全体の高さは、チタンプレートの純粋な縦幅。
// したがって、切り出すべき正方形の一辺は、高さ（contentHeight）そのものに設定すると、
// 完全に「上下の白い余白」を削ぎ落とした正方形になります！
let side = contentHeight

let cropX = centerX - side / 2
let cropY = centerY - side / 2

print("\n--- Proposed Content-Fit 1:1 Crop Box ---")
print("NSRect(x: \(cropX), y: \(cropY), width: \(side), height: \(side))")
