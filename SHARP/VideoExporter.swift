import Foundation
import AVFoundation
import AppKit

class VideoExporter: ObservableObject {
    @Published var isExporting = false
    @Published var progress: Double = 0.0
    
    private var assetWriter: AVAssetWriter?
    private var assetWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    
    private var frameCount: Int = 0
    private var totalFrames: Int = 0
    private var fps: Int = 60
    private var size: CGSize = CGSize(width: 1920, height: 1080)
    
    private var completion: ((URL?) -> Void)?
    
    func startExport(to url: URL, size: CGSize, fps: Int, duration: Double, completion: @escaping (URL?) -> Void) {
        self.size = size
        self.fps = fps
        self.totalFrames = Int(duration * Double(fps))
        self.frameCount = 0
        self.completion = completion
        self.isExporting = true
        self.progress = 0.0
        
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            
            assetWriter = try AVAssetWriter(outputURL: url, fileType: .mp4)
            
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: size.width,
                AVVideoHeightKey: size.height
            ]
            
            assetWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            assetWriterInput?.expectsMediaDataInRealTime = false
            
            let sourceBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height
            ]
            
            pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: assetWriterInput!,
                sourcePixelBufferAttributes: sourceBufferAttributes
            )
            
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
        autoreleasepool {
            guard let assetWriterInput = assetWriterInput, assetWriterInput.isReadyForMoreMediaData else { return }
            guard let pixelBufferAdaptor = pixelBufferAdaptor else { return }
            
            let frameTime = CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(fps))
            
            if let pixelBuffer = pixelBufferFromImage(image: image, size: size) {
                pixelBufferAdaptor.append(pixelBuffer, withPresentationTime: frameTime)
                frameCount += 1
                progress = Double(frameCount) / Double(totalFrames)
            } else {
                print("VideoExporter ERROR: Failed to create pixel buffer for frame \(frameCount). Check dimensions: \(size.width)x\(size.height)")
            }
        }
        
        if frameCount >= totalFrames {
            finishExport()
        }
    }
    
    private func finishExport() {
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
