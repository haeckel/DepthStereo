import QuickLookThumbnailing
import Cocoa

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

    enum CodingKeys: String, CodingKey {
        case id, thumbnail, position, target, up, fov, roll, focus, depth, duration, waitTime, interpolation, fps, useFrameDrop, useCameraShake, shakeSpeed, videoPreset, orbitAngle, orbitDirection, moveAxis, moveAmount, repeats, modelOffset, modelOffsetX, modelOffsetY, swingPivot, shakeAmount, isLocked
        case lightingEnabled, lightAzimuth, lightElevation, lightIntensity, ambientIntensity, shadowContrast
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
        isPlayContinuously = try container.decodeIfPresent(Bool.self, forKey: .isPlayContinuously) ?? false
        isLoopSequence = try container.decodeIfPresent(Bool.self, forKey: .isLoopSequence) ?? true
        exportFrameDrop = try container.decodeIfPresent(Int.self, forKey: .exportFrameDrop) ?? 6
        useFrameDrop = try container.decodeIfPresent(Bool.self, forKey: .useFrameDrop) ?? false
    }
}

// MARK: - Thumbnail Provider
class ThumbnailProvider: QLThumbnailProvider {
    
    override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        
        NSLog("[SplatStereoThumbnail] Starting thumbnail generation for URL: %@", request.fileURL.path)
        do {
            let data = try Data(contentsOf: request.fileURL)
            let decoder = JSONDecoder()
            let project: ProjectData
            do {
                project = try decoder.decode(ProjectData.self, from: data)
            } catch {
                NSLog("[SplatStereoThumbnail] JSON Decode failed: %@", error.localizedDescription)
                throw error
            }
            
            guard let firstBookmark = project.bookmarks.first else {
                NSLog("[SplatStereoThumbnail] No bookmarks found in project")
                handler(nil, nil)
                return
            }
            
            guard let thumbData = firstBookmark.thumbnail else {
                NSLog("[SplatStereoThumbnail] No thumbnail data found in first bookmark")
                handler(nil, nil)
                return
            }
            
            guard let image = NSImage(data: thumbData) else {
                NSLog("[SplatStereoThumbnail] Failed to create NSImage from thumbnail data. Data size: %d bytes", thumbData.count)
                handler(nil, nil)
                return
            }
            
            NSLog("[SplatStereoThumbnail] Image created successfully. Size: %f x %f", image.size.width, image.size.height)
            
            // 画像のアスペクト比を保持したまま maximumSize に収まる contextSize を計算する
            let imgSize = image.size
            let targetSize = request.maximumSize
            let widthRatio = targetSize.width / imgSize.width
            let heightRatio = targetSize.height / imgSize.height
            let ratio = min(widthRatio, heightRatio)
            let contextSize = CGSize(width: (imgSize.width * ratio).rounded(), height: (imgSize.height * ratio).rounded())
            
            NSLog("[SplatStereoThumbnail] contextSize: %f x %f", contextSize.width, contextSize.height)
            
            let reply = QLThumbnailReply(contextSize: contextSize) { (context: CGContext) -> Bool in
                // 渡された CGContext から NSGraphicsContext を作成し、現在のスレッドのコンテキストとして設定する
                let nsContext = NSGraphicsContext(cgContext: context, flipped: false)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = nsContext
                
                // contextSize 全体に画像を描画（余白なし）
                let drawRect = NSRect(origin: .zero, size: contextSize)
                
                // 1. サムネイル画像を描画
                image.draw(in: drawRect, from: .zero, operation: .copy, fraction: 1.0)
                
                // 2. SS赤丸バッジを描画
                let badgeWidth = drawRect.width * 0.25
                let badgeHeight = drawRect.height * 0.25
                let badgeSize = CGSize(width: badgeWidth, height: badgeHeight)
                
                let badgeRect = NSRect(
                    x: drawRect.maxX - badgeSize.width - (drawRect.width * 0.04),
                    y: drawRect.minY + (drawRect.height * 0.04),
                    width: badgeSize.width,
                    height: badgeSize.height
                )
                
                context.saveGState()
                
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
                shadow.shadowOffset = NSSize(width: 0, height: -badgeSize.height * 0.08)
                shadow.shadowBlurRadius = badgeSize.width * 0.1
                shadow.set()
                
                let badgePath = NSBezierPath(ovalIn: badgeRect)
                NSColor(red: 0.95, green: 0.18, blue: 0.18, alpha: 1.0).set()
                badgePath.fill()
                
                context.restoreGState()
                
                NSColor.white.set()
                badgePath.lineWidth = badgeSize.width * 0.08
                badgePath.stroke()
                
                let text = "SS"
                let fontSize = badgeSize.height * 0.5
                let font = NSFont.systemFont(ofSize: fontSize, weight: .black)
                let textAttributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: NSColor.white
                ]
                
                let textSize = text.size(withAttributes: textAttributes)
                let textRect = NSRect(
                    x: badgeRect.midX - (textSize.width / 2),
                    y: badgeRect.midY - (textSize.height / 2) + (badgeSize.height * 0.02),
                    width: textSize.width,
                    height: textSize.height
                )
                text.draw(in: textRect, withAttributes: textAttributes)
                
                NSGraphicsContext.restoreGraphicsState()
                return true
            }
            
            NSLog("[SplatStereoThumbnail] Successfully created QLThumbnailReply")
            handler(reply, nil)
            return
            
        } catch {
            NSLog("[SplatStereoThumbnail] Failed with error: %@", error.localizedDescription)
            handler(nil, error)
        }
    }
}
