import Foundation
import AppKit

let workspaceDir = "/Users/okano/Desktop/DEV/SplatStereo"
let sourcePath = "\(workspaceDir)/SHARP/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png"

print("Checking file at path: \(sourcePath)")
let fileExists = FileManager.default.fileExists(atPath: sourcePath)
print("File exists: \(fileExists)")

guard let image = NSImage(contentsOfFile: sourcePath) else {
    print("Error: Could not init NSImage with file.")
    exit(1)
}
print("NSImage size: \(image.size)")

guard let tiffData = image.tiffRepresentation else {
    print("Error: Could not get tiffRepresentation.")
    exit(1)
}
print("TIFF data bytes: \(tiffData.count)")

guard let bitmap = NSBitmapImageRep(data: tiffData) else {
    print("Error: Could not init NSBitmapImageRep.")
    exit(1)
}

let width = bitmap.pixelsWide
let height = bitmap.pixelsHigh
print("Image Dimensions: \(width) x \(height)")

// stride を正数（マイナスステップの時はstride(from:to:by:)ではなくstride(from:through:by:)で負の値を指定する必要がある）
// 以前のコード： stride(from: height - 1, through: 0, by: 16) は `by: 16` と正の数になっていたため、height - 1 が 1023 だと 0 には到達せず、ループが一度も実行されなかった可能性があります！
// 負のステップは `by: -16` にする必要があります！
for y in stride(from: height - 1, through: 0, by: -16) {
    var whiteCount = 0
    var darkCount = 0
    
    for x in 0..<width {
        if let color = bitmap.colorAt(x: x, y: y) {
            let r = color.redComponent * 255
            let g = color.greenComponent * 255
            let b = color.blueComponent * 255
            
            if r >= 200 && g >= 200 && b >= 200 {
                whiteCount += 1
            } else if r < 150 && g < 150 && b < 150 {
                darkCount += 1
            }
        }
    }
    
    let whitePct = Double(whiteCount) / Double(width) * 100
    let darkPct = Double(darkCount) / Double(width) * 100
    print(String(format: "Y: %4d | White: %5.1f%% (%3d) | Dark: %5.1f%% (%3d) | Other: %5.1f%%", y, whitePct, whiteCount, darkPct, darkCount, 100.0 - whitePct - darkPct))
}
