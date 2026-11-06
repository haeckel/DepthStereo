import QuickLookThumbnailing
import Cocoa
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// MARK: - Codable Models (Fully identical to ContentView.swift for robust legacy compatibility)
struct Bookmark: Identifiable, Codable, Equatable {
    let id: UUID
    let thumbnail: Data? // Base64 or raw data
    var position: [Double]
    var target: [Double]
    var up: [Double]
    var fov: Double
    var roll: Double
    var focus: Double
    var depth: Double
    var duration: Double = 5.0
    var waitTime: Double = 0.0
    var interpolation: String = "default"
    var fps: Int = 10
    var useFrameDrop: Bool = false
    var useCameraShake: Bool = false
    var shakeSpeed: Int = 5
    var videoPreset: String = "bookmark"
    var orbitAngle: Double = 20.0
    var orbitDirection: Int = 1
    var moveAxis: String = "horizontal"
    var moveAmount: Double = 1.5
    var repeats: Double = 1.0
    var modelOffset: Double = 0.0
    var modelOffsetX: Double = 0.0
    var modelOffsetY: Double = 0.0
    var shakeAmount: Double = 0.5
    var swingPivot: Double = 0.0
    var isLocked: Bool = false
    
    // リアルタイム陰影（ライティング）設定
    var lightingEnabled: Bool?
    var lightAzimuth: Double?
    var lightElevation: Double?
    var lightIntensity: Double?
    var ambientIntensity: Double?
    var shadowContrast: Double?

    // 画像調整設定
    var restoreBlackPoint: Double?
    var brightness: Double?
    var contrast: Double?

    enum CodingKeys: String, CodingKey {
        case id, thumbnail, position, target, up, fov, roll, focus, depth, duration, waitTime, interpolation, fps, useFrameDrop, useCameraShake, shakeSpeed, videoPreset, orbitAngle, orbitDirection, moveAxis, moveAmount, repeats, modelOffset, modelOffsetX, modelOffsetY, swingPivot, shakeAmount, isLocked
        case lightingEnabled, lightAzimuth, lightElevation, lightIntensity, ambientIntensity, shadowContrast
        case restoreBlackPoint, brightness, contrast
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        thumbnail = try container.decodeIfPresent(Data.self, forKey: .thumbnail)
        position = try container.decode([Double].self, forKey: .position)
        target = try container.decode([Double].self, forKey: .target)
        up = try container.decode([Double].self, forKey: .up)
        fov = try container.decode(Double.self, forKey: .fov)
        roll = try container.decode(Double.self, forKey: .roll)
        focus = try container.decode(Double.self, forKey: .focus)
        depth = try container.decode(Double.self, forKey: .depth)
        duration = try container.decodeIfPresent(Double.self, forKey: .duration) ?? 5.0
        waitTime = try container.decodeIfPresent(Double.self, forKey: .waitTime) ?? 0.0
        interpolation = try container.decodeIfPresent(String.self, forKey: .interpolation) ?? "default"
        fps = try container.decodeIfPresent(Int.self, forKey: .fps) ?? 10
        useFrameDrop = try container.decodeIfPresent(Bool.self, forKey: .useFrameDrop) ?? false
        useCameraShake = try container.decodeIfPresent(Bool.self, forKey: .useCameraShake) ?? false
        shakeSpeed = try container.decodeIfPresent(Int.self, forKey: .shakeSpeed) ?? 5
        videoPreset = try container.decodeIfPresent(String.self, forKey: .videoPreset) ?? "bookmark"
        orbitAngle = try container.decodeIfPresent(Double.self, forKey: .orbitAngle) ?? 20.0
        orbitDirection = try container.decodeIfPresent(Int.self, forKey: .orbitDirection) ?? 1
        moveAxis = try container.decodeIfPresent(String.self, forKey: .moveAxis) ?? "horizontal"
        moveAmount = try container.decodeIfPresent(Double.self, forKey: .moveAmount) ?? 1.5
        repeats = try container.decodeIfPresent(Double.self, forKey: .repeats) ?? 1.0
        modelOffset = try container.decodeIfPresent(Double.self, forKey: .modelOffset) ?? 0.0
        modelOffsetX = try container.decodeIfPresent(Double.self, forKey: .modelOffsetX) ?? 0.0
        modelOffsetY = try container.decodeIfPresent(Double.self, forKey: .modelOffsetY) ?? 0.0
        swingPivot = try container.decodeIfPresent(Double.self, forKey: .swingPivot) ?? 0.0
        shakeAmount = try container.decodeIfPresent(Double.self, forKey: .shakeAmount) ?? 0.5
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        
        lightingEnabled = try container.decodeIfPresent(Bool.self, forKey: .lightingEnabled)
        lightAzimuth = try container.decodeIfPresent(Double.self, forKey: .lightAzimuth)
        lightElevation = try container.decodeIfPresent(Double.self, forKey: .lightElevation)
        lightIntensity = try container.decodeIfPresent(Double.self, forKey: .lightIntensity)
        ambientIntensity = try container.decodeIfPresent(Double.self, forKey: .ambientIntensity)
        shadowContrast = try container.decodeIfPresent(Double.self, forKey: .shadowContrast)
        
        restoreBlackPoint = try container.decodeIfPresent(Double.self, forKey: .restoreBlackPoint)
        brightness = try container.decodeIfPresent(Double.self, forKey: .brightness)
        contrast = try container.decodeIfPresent(Double.self, forKey: .contrast)
    }
}

struct ProjectSettings: Codable {
    let stereoMode: Int
    let focus: Double
    let depth: Double
    let roll: Double
    let bgMode: Int
    let backgroundColor: String
    let backgroundColorBottom: String
    let displayMode: Int
    let stereoBorderSize: Double
    let stereoBorderColor: String
    let fov: Double
    let isSwapped: Bool
    let modelOffset: Double
    let modelOffsetX: Double
    let modelOffsetY: Double
    
    // プロジェクト全体のライティング設定
    let lightingEnabled: Bool
    let lightAzimuth: Double
    let lightElevation: Double
    let lightIntensity: Double

    enum CodingKeys: String, CodingKey {
        case stereoMode, focus, depth, roll, bgMode, backgroundColor, backgroundColorBottom, displayMode, stereoBorderSize, stereoBorderColor, fov, isSwapped, modelOffset, modelOffsetX, modelOffsetY
        case lightingEnabled, lightAzimuth, lightElevation, lightIntensity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stereoMode = try container.decodeIfPresent(Int.self, forKey: .stereoMode) ?? 4
        focus = try container.decodeIfPresent(Double.self, forKey: .focus) ?? 0.0
        depth = try container.decodeIfPresent(Double.self, forKey: .depth) ?? 30.0
        roll = try container.decodeIfPresent(Double.self, forKey: .roll) ?? 0.0
        bgMode = try container.decodeIfPresent(Int.self, forKey: .bgMode) ?? 0
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor) ?? "#000000FF"
        backgroundColorBottom = try container.decodeIfPresent(String.self, forKey: .backgroundColorBottom) ?? "#333333FF"
        displayMode = try container.decodeIfPresent(Int.self, forKey: .displayMode) ?? 0
        stereoBorderSize = try container.decodeIfPresent(Double.self, forKey: .stereoBorderSize) ?? 2.0
        stereoBorderColor = try container.decodeIfPresent(String.self, forKey: .stereoBorderColor) ?? "#000000FF"
        fov = try container.decodeIfPresent(Double.self, forKey: .fov) ?? 45.0
        isSwapped = try container.decodeIfPresent(Bool.self, forKey: .isSwapped) ?? false
        modelOffset = try container.decodeIfPresent(Double.self, forKey: .modelOffset) ?? 0.0
        modelOffsetX = try container.decodeIfPresent(Double.self, forKey: .modelOffsetX) ?? 0.0
        modelOffsetY = try container.decodeIfPresent(Double.self, forKey: .modelOffsetY) ?? 0.0
        
        lightingEnabled = try container.decodeIfPresent(Bool.self, forKey: .lightingEnabled) ?? false
        lightAzimuth = try container.decodeIfPresent(Double.self, forKey: .lightAzimuth) ?? 45.0
        lightElevation = try container.decodeIfPresent(Double.self, forKey: .lightElevation) ?? 50.0
        lightIntensity = try container.decodeIfPresent(Double.self, forKey: .lightIntensity) ?? 1.0
    }
}

struct ProjectData: Codable {
    let plyPath: String?
    let bookmarks: [Bookmark]
    let settings: ProjectSettings
    let exportPreset: String
    let exportDuration: Double
    let exportRepeats: Int
    let isSmoothTransition: Bool
    let isPlayContinuously: Bool
    let isLoopSequence: Bool
    let exportFrameDrop: Int
    let useFrameDrop: Bool

    enum CodingKeys: String, CodingKey {
        case plyPath, bookmarks, settings, exportPreset, exportDuration, exportRepeats, isSmoothTransition, isPlayContinuously, isLoopSequence, exportFrameDrop, useFrameDrop
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        plyPath = try container.decodeIfPresent(String.self, forKey: .plyPath)
        bookmarks = try container.decode([Bookmark].self, forKey: .bookmarks)
        settings = try container.decode(ProjectSettings.self, forKey: .settings)
        exportPreset = try container.decodeIfPresent(String.self, forKey: .exportPreset) ?? "bookmark"
        exportDuration = try container.decodeIfPresent(Double.self, forKey: .exportDuration) ?? 5.0
        
        if let d = try? container.decodeIfPresent(Double.self, forKey: .exportRepeats) {
            exportRepeats = Int(d)
        } else {
            exportRepeats = try container.decodeIfPresent(Int.self, forKey: .exportRepeats) ?? 1
        }
        isSmoothTransition = try container.decodeIfPresent(Bool.self, forKey: .isSmoothTransition) ?? true
        isPlayContinuously = try container.decodeIfPresent(Bool.self, forKey: .isPlayContinuously) ?? true
        isLoopSequence = try container.decodeIfPresent(Bool.self, forKey: .isLoopSequence) ?? true
        exportFrameDrop = try container.decodeIfPresent(Int.self, forKey: .exportFrameDrop) ?? 6
        useFrameDrop = try container.decodeIfPresent(Bool.self, forKey: .useFrameDrop) ?? false
    }
}

// MARK: - Thumbnail Provider
@objc(ThumbnailProvider)
class ThumbnailProvider: QLThumbnailProvider {
    
    override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let accessed = request.fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                request.fileURL.stopAccessingSecurityScopedResource()
            }
        }
        
        do {
            let data = try Data(contentsOf: request.fileURL)
            let decoder = JSONDecoder()
            let project = try decoder.decode(ProjectData.self, from: data)
            
            guard let firstBookmark = project.bookmarks.first,
                  let thumbData = firstBookmark.thumbnail,
                  let imageSource = CGImageSourceCreateWithData(thumbData as CFData, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
                handler(nil, nil)
                return
            }
            
            let width = cgImage.width
            let height = cgImage.height
            let imgSize = CGSize(width: width, height: height)
            
            // QLThumbnailReply を contextSize & drawingBlock 方式で初期化
            let reply = QLThumbnailReply(contextSize: imgSize) { (cgContext) -> Bool in
                // 1. 元の画像を描画
                cgContext.draw(cgImage, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
                
                // 2. DSエメラルドグリーン丸バッジを描画
                let badgeWidth = Double(width) * 0.25
                let badgeHeight = Double(height) * 0.25
                let badgeRect = CGRect(
                    x: Double(width) - badgeWidth - (Double(width) * 0.04),
                    y: Double(height) * 0.04, // 左下原点なので、下から 4% 上
                    width: badgeWidth,
                    height: badgeHeight
                )
                
                cgContext.saveGState()
                
                // 影の設定
                let shadowColor = NSColor.black.withAlphaComponent(0.35).cgColor
                let shadowOffset = CGSize(width: 0, height: -badgeHeight * 0.08)
                let shadowBlur = badgeWidth * 0.1
                cgContext.setShadow(offset: shadowOffset, blur: shadowBlur, color: shadowColor)
                
                // エメラルドグリーン丸の塗りつぶし (#10B981系)
                cgContext.setFillColor(red: 0.08, green: 0.72, blue: 0.45, alpha: 1.0)
                cgContext.fillEllipse(in: badgeRect)
                
                cgContext.restoreGState()
                
                // 白い境界線を描画
                cgContext.setStrokeColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
                cgContext.setLineWidth(badgeWidth * 0.08)
                cgContext.strokeEllipse(in: badgeRect)
                
                // 3. "DS" テキストを描画 (CoreText を使用)
                let text = "DS"
                let fontSize = badgeHeight * 0.5
                let ctFont = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
                
                let textAttributes: [NSAttributedString.Key: Any] = [
                    .font: ctFont,
                    .foregroundColor: NSColor.white.cgColor
                ]
                
                let attributedString = NSAttributedString(string: text, attributes: textAttributes)
                let line = CTLineCreateWithAttributedString(attributedString)
                
                let textBounds = CTLineGetBoundsWithOptions(line, [])
                let textX = badgeRect.midX - (textBounds.width / 2.0)
                let textY = badgeRect.midY - (textBounds.height / 2.0) - textBounds.minY
                
                cgContext.textPosition = CGPoint(x: textX, y: textY)
                CTLineDraw(line, cgContext)
                
                return true
            }
            
            handler(reply, nil)
            return
            
        } catch {
            handler(nil, error)
        }
    }
}
