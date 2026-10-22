import Foundation
import AVFoundation
import AppKit
import VideoToolbox
import CoreMedia

class VideoExporter: ObservableObject {
    @Published var isExporting = false
    @Published var progress: Double = 0.0
    
    private var assetWriter: AVAssetWriter?
    private var assetWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var taggedBufferGroupAdaptor: AVAssetWriterInputTaggedPixelBufferGroupAdaptor?
    
    private var frameCount: Int = 0
    private var totalFrames: Int = 0
    private var fps: Int = 60
    private var size: CGSize = CGSize(width: 1920, height: 1080)
    private var isSpatial: Bool = false
    
    private var completion: ((URL?) -> Void)?
    
    // Prevents finishExport() from being called more than once (e.g. if a late
    // FrameCaptured notification arrives while finishWriting is in-flight).
    private var isFinishing: Bool = false

    func startExport(to url: URL, size: CGSize, fps: Int, duration: Double, isSpatial: Bool = false, fov: Double = 35.0, completion: @escaping (URL?) -> Void) {
        self.isSpatial = isSpatial
        self.fps = fps
        self.totalFrames = Int(duration * Double(fps))
        self.frameCount = 0
        self.completion = completion
        self.isExporting = true
        self.isFinishing = false
        self.progress = 0.0
        
        // HEVC hardware encoder requires width and height to be multiples of 16 for stability
        if isSpatial {
            let width16 = Int(size.width) - (Int(size.width) % 16)
            let height16 = Int(size.height) - (Int(size.height) % 16)
            self.size = CGSize(width: width16, height: height16)
        } else {
            self.size = size
        }
        
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            
            let fileType: AVFileType = isSpatial ? .mov : .mp4
            assetWriter = try AVAssetWriter(outputURL: url, fileType: fileType)
            
            if isSpatial {
                // Add QuickTime metadata items to identify the file as Spatial Video
                let versionItem = AVMutableMetadataItem()
                versionItem.keySpace = .quickTimeMetadata
                versionItem.key = "com.apple.quicktime.spatial.format-version" as NSString
                versionItem.value = "1.0" as NSString
                
                let aggressorsItem = AVMutableMetadataItem()
                aggressorsItem.keySpace = .quickTimeMetadata
                aggressorsItem.key = "com.apple.quicktime.spatial.aggressors-seen" as NSString
                aggressorsItem.value = 0 as NSNumber
                
                assetWriter?.metadata = [versionItem, aggressorsItem]
                
                // Configure stereoscopic MV-HEVC compression properties
                // Appleの空間ビデオ規格（およびサードパーティ製変換ツールでの互換性）を完全に満たすため、
                // カメラベースライン（マイクロメートル単位: 65mm = 65,000）と水平視差調整値（0）を明示的に追加します。
                let multiviewCompressionProperties: [String: Any] = [
                    kVTCompressionPropertyKey_MVHEVCVideoLayerIDs as String: [0, 1],
                    kVTCompressionPropertyKey_MVHEVCViewIDs as String: [0, 1],
                    kVTCompressionPropertyKey_MVHEVCLeftAndRightViewIDs as String: [0, 1],
                    kVTCompressionPropertyKey_HasLeftStereoEyeView as String: true,
                    kVTCompressionPropertyKey_HasRightStereoEyeView as String: true,
                    kVTCompressionPropertyKey_StereoCameraBaseline as String: 65000 as Int32,
                    kVTCompressionPropertyKey_HorizontalDisparityAdjustment as String: 0 as Int32,
                    kCMFormatDescriptionExtension_HorizontalFieldOfView as String: Int32(fov * 1000)
                ]
                
                let videoSettings: [String: Any] = [
                    AVVideoCodecKey: AVVideoCodecType.hevc,
                    AVVideoWidthKey: self.size.width,
                    AVVideoHeightKey: self.size.height,
                    AVVideoCompressionPropertiesKey: multiviewCompressionProperties
                ]
                
                assetWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
                assetWriterInput?.expectsMediaDataInRealTime = false
                
                let sourceBufferAttributes: [String: Any] = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                    kCVPixelBufferWidthKey as String: self.size.width,
                    kCVPixelBufferHeightKey as String: self.size.height
                ]
                
                taggedBufferGroupAdaptor = AVAssetWriterInputTaggedPixelBufferGroupAdaptor(
                    assetWriterInput: assetWriterInput!,
                    sourcePixelBufferAttributes: sourceBufferAttributes
                )
            } else {
                let videoSettings: [String: Any] = [
                    AVVideoCodecKey: AVVideoCodecType.h264,
                    AVVideoWidthKey: self.size.width,
                    AVVideoHeightKey: self.size.height
                ]
                
                assetWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
                assetWriterInput?.expectsMediaDataInRealTime = false
                
                let sourceBufferAttributes: [String: Any] = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                    kCVPixelBufferWidthKey as String: self.size.width,
                    kCVPixelBufferHeightKey as String: self.size.height
                ]
                
                pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                    assetWriterInput: assetWriterInput!,
                    sourcePixelBufferAttributes: sourceBufferAttributes
                )
            }
            
            if assetWriter!.canAdd(assetWriterInput!) {
                assetWriter!.add(assetWriterInput!)
            }
            
            assetWriter!.startWriting()
            assetWriter!.startSession(atSourceTime: .zero)
            
        } catch {
            print("VideoExporter: Error starting writer: \(error)")
            cleanUp(url: nil)
        }
    }
    
    func appendFrame(image: NSImage) {
        // Guard against late-arriving frames after finishExport has been called.
        guard !isFinishing else { return }
        // Guard against a writer that ended up in a failed/unknown state.
        guard assetWriter?.status == .writing else {
            print("VideoExporter: Skipping frame – writer status is \(assetWriter?.status.rawValue ?? -1)")
            return
        }

        autoreleasepool {
            guard let assetWriterInput = assetWriterInput, assetWriterInput.isReadyForMoreMediaData else {
                print("VideoExporter: assetWriterInput is not ready for more media data at frame \(frameCount)")
                return
            }
            guard let pixelBufferAdaptor = pixelBufferAdaptor else { return }
            
            let frameTime = CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(fps))
            
            if let pixelBuffer = pixelBufferFromImage(image: image, size: size) {
                pixelBufferAdaptor.append(pixelBuffer, withPresentationTime: frameTime)
                frameCount += 1
                progress = Double(frameCount) / Double(totalFrames)
                let pct = Int(progress * 100)
                if frameCount == 1 || frameCount >= totalFrames || pct % 10 == 0 {
                    print("[VideoExporter] Appended frame \(frameCount)/\(totalFrames) (\(pct)%)")
                }
            } else {
                print("VideoExporter ERROR: Failed to create pixel buffer for frame \(frameCount). Check dimensions: \(size.width)x\(size.height)")
            }
        }
        
        if frameCount >= totalFrames {
            finishExport()
        }
    }
    
    func appendSpatialFrame(leftImage: NSImage, rightImage: NSImage) {
        guard !isFinishing else { return }
        guard assetWriter?.status == .writing else {
            print("VideoExporter: Skipping spatial frame – writer status is \(assetWriter?.status.rawValue ?? -1)")
            return
        }

        autoreleasepool {
            guard let assetWriterInput = assetWriterInput, assetWriterInput.isReadyForMoreMediaData else {
                print("VideoExporter: assetWriterInput is not ready for more spatial media data at frame \(frameCount)")
                return
            }
            guard let taggedBufferGroupAdaptor = taggedBufferGroupAdaptor else { return }
            
            let frameTime = CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(fps))
            
            if let leftBuffer = pixelBufferFromImage(image: leftImage, size: size),
               let rightBuffer = pixelBufferFromImage(image: rightImage, size: size) {
                
                let leftTaggedBuffer = CMTaggedBuffer(tags: [.videoLayerID(0), .stereoView(.leftEye)], pixelBuffer: leftBuffer)
                let rightTaggedBuffer = CMTaggedBuffer(tags: [.videoLayerID(1), .stereoView(.rightEye)], pixelBuffer: rightBuffer)
                
                let success = taggedBufferGroupAdaptor.appendTaggedBuffers([leftTaggedBuffer, rightTaggedBuffer], withPresentationTime: frameTime)
                if success {
                    frameCount += 1
                    progress = Double(frameCount) / Double(totalFrames)
                    let pct = Int(progress * 100)
                    if frameCount == 1 || frameCount >= totalFrames || pct % 10 == 0 {
                        print("[VideoExporter] Appended spatial frame \(frameCount)/\(totalFrames) (\(pct)%)")
                    }
                } else {
                    print("VideoExporter ERROR: Failed to append tagged buffers at frame \(frameCount)")
                }
            } else {
                print("VideoExporter ERROR: Failed to create pixel buffers for spatial frame \(frameCount)")
            }
        }
        
        if frameCount >= totalFrames {
            finishExport()
        }
    }
    
    private func finishExport() {
        // Prevent double-call: if finishWriting is already in-flight, bail out.
        guard !isFinishing else {
            print("VideoExporter: finishExport() called again while already finishing – ignored.")
            return
        }
        guard assetWriter?.status == .writing else {
            print("VideoExporter: Cannot finish – writer status is \(assetWriter?.status.rawValue ?? -1)")
            cleanUp(url: nil)
            return
        }
        isFinishing = true
        assetWriterInput?.markAsFinished()
        assetWriter?.finishWriting { [weak self] in
            guard let self = self else { return }
            let url = self.assetWriter?.outputURL
            DispatchQueue.main.async {
                self.isExporting = false
                self.completion?(url)
            }
        }
    }
    
    func cancelExport() {
        guard isExporting && !isFinishing else { return }
        isFinishing = true
        assetWriter?.cancelWriting()
        isExporting = false
        
        DispatchQueue.main.async {
            self.completion?(nil)
            self.completion = nil
        }
    }
    
    private func cleanUp(url: URL?) {
        isExporting = false
        completion?(url)
    }
    
    private func pixelBufferFromImage(image: NSImage, size: CGSize) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let options: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32ARGB,
            options as CFDictionary,
            &pixelBuffer
        )
        
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }
        
        CVPixelBufferLockBaseAddress(buffer, [])
        let pixelData = CVPixelBufferGetBaseAddress(buffer)
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: pixelData,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: rgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        
        guard let cgContext = context else {
            CVPixelBufferUnlockBaseAddress(buffer, [])
            return nil
        }
        
        // Draw the NSImage into the context
        let graphicsContext = NSGraphicsContext(cgContext: cgContext, flipped: false)
        NSGraphicsContext.current = graphicsContext
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.current = nil
        
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return buffer
    }
}
