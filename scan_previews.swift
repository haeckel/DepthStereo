import Foundation
import AppKit

let workspaceDir = "/Users/okano/Desktop/DEV/SplatStereo"
let files = [
    "preview_wide_660.png",
    "preview_balanced_600.png",
    "preview_close_520.png",
    "preview_no_margins.png", // 私が切り抜いたもの
    "preview_1to1_icon.png",
    "preview_masked.png"
]

for filename in files {
    let path = "\(workspaceDir)/\(filename)"
    guard let image = NSImage(contentsOfFile: path),
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData) else {
        print("Error loading: \(filename)")
        continue
    }
    
    let width = bitmap.pixelsWide
    let height = bitmap.pixelsHigh
    
    print("\n--- Scanning \(filename) (Dimensions: \(width)x\(height)) ---")
    
    // 下端（Y: 0〜100）および上端（Y: 924〜1023）付近に「白い余白」がどれくらい残っているか？
    // 白のピクセル（RGB >= 200）の全ピクセルに対する割合
    var whiteCount = 0
    var totalCount = 0
    
    // 下端 10%
    for y in 0..<(height / 10) {
        for x in 0..<width {
            if let color = bitmap.colorAt(x: x, y: y) {
                let r = color.redComponent * 255
                let g = color.greenComponent * 255
                let b = color.blueComponent * 255
                if r >= 200 && g >= 200 && b >= 200 {
                    whiteCount += 1
                }
                totalCount += 1
            }
        }
    }
    let bottomWhitePct = Double(whiteCount) / Double(totalCount) * 100
    
    // 上端 10%
    whiteCount = 0
    totalCount = 0
    for y in (height - height / 10)..<height {
        for x in 0..<width {
            if let color = bitmap.colorAt(x: x, y: y) {
                let r = color.redComponent * 255
                let g = color.greenComponent * 255
                let b = color.blueComponent * 255
                if r >= 200 && g >= 200 && b >= 200 {
                    whiteCount += 1
                }
                totalCount += 1
            }
        }
    }
    let topWhitePct = Double(whiteCount) / Double(totalCount) * 100
    
    print(String(format: "Bottom 10%% White Ratio: %.2f%%", bottomWhitePct))
    print(String(format: "Top 10%% White Ratio:    %.2f%%", topWhitePct))
}
