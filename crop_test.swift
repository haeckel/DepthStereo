import Foundation
import AppKit
import CoreGraphics

let workspaceDir = "/Users/okano/Desktop/DEV/SplatStereo"
let sourcePath = "\(workspaceDir)/SHARP/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png"
let previewPath = "\(workspaceDir)/preview_no_margins.png"

print("Loading image from: \(sourcePath)")
guard let sourceImage = NSImage(contentsOfFile: sourcePath) else {
    print("Error: Could not load source image.")
    exit(1)
}

// 検出されたチタンカメラボディのみを正確に切り出す1:1の領域
// 下端 Y: 60, 上端 Y: 980 を想定（縦幅 920）
// 中心 X: 512 から 920px の幅を切り出す -> X: 52
let cropRect = NSRect(x: 52, y: 60, width: 920, height: 920)
print("Crop rect: \(cropRect)")

guard let cgImage = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("Error: Could not get CGImage.")
    exit(1)
}

guard let croppedCgImage = cgImage.cropping(to: cropRect) else {
    print("Error: Failed to crop CGImage.")
    exit(1)
}

// 1024x1024 px へ拡大
let targetSize = NSSize(width: 1024, height: 1024)
let resizedImage = NSImage(size: targetSize)
resizedImage.lockFocus()
if let context = NSGraphicsContext.current?.cgContext {
    context.interpolationQuality = .high
    context.draw(croppedCgImage, in: CGRect(origin: .zero, size: targetSize))
}
resizedImage.unlockFocus()

// PNGとして保存
guard let tiffData = resizedImage.tiffRepresentation,
      let bitmapRep = NSBitmapImageRep(data: tiffData),
      let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
    print("Error: Failed to convert to PNG.")
    exit(1)
}

do {
    try pngData.write(to: URL(fileURLWithPath: previewPath))
    print("Saved cropped preview to: \(previewPath)")
} catch {
    print("Error saving PNG: \(error)")
}
