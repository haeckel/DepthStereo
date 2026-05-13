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

print("--- Sampling Pixels (X: 10 vs X: 512) ---")
for y in stride(from: height - 1, through: 0, by: -64) {
    let colorLeft = bitmap.colorAt(x: 10, y: y) ?? NSColor.clear
    let rL = Int(colorLeft.redComponent * 255)
    let gL = Int(colorLeft.greenComponent * 255)
    let bL = Int(colorLeft.blueComponent * 255)
    let aL = colorLeft.alphaComponent
    
    let colorMid = bitmap.colorAt(x: width / 2, y: y) ?? NSColor.clear
    let rM = Int(colorMid.redComponent * 255)
    let gM = Int(colorMid.greenComponent * 255)
    let bM = Int(colorMid.blueComponent * 255)
    let aM = colorMid.alphaComponent
    
    print(String(format: "Y:%4d | Left (X=10): R:%3d G:%3d B:%3d A:%.1f | Mid (X=512): R:%3d G:%3d B:%3d A:%.1f", 
                 y, rL, gL, bL, aL, rM, gM, bM, aM))
}
