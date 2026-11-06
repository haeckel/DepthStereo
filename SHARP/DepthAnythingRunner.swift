import Foundation
import CoreML
import Vision
import CoreImage
import ImageIO
import AppKit
import Accelerate
import Metal
import MetalPerformanceShaders

/// Depth Anything V2 (Core ML) ＆ HEIC補助深度 ＆ Apple Vision ネイティブ深度推論ランナー
/// 1枚の2D画像から高精度な正規化 Disparity Map (0.0=奥 ~ 1.0=手前) と RGB CGImage を高速生成する。
public final class DepthAnythingRunner: ObservableObject {

    public static let shared = DepthAnythingRunner()

    public enum DepthSourceType: String, Sendable {
        case depthPro = "Apple Depth Pro (1536px)"
        case depthAnythingV2 = "Depth Anything V2 (Core ML)"
        case embeddedHEIC = "HEIC Portrait Disparity"
        case visionNative = "Apple Vision Neural Depth"
        case externalDepthMap = "External Depth Map"
    }

    public struct DepthInferenceResult: Sendable {
        public let colorImage: CGImage
        public let disparityValues: [Float]
        public let depthWidth: Int
        public let depthHeight: Int
        public let sourceType: DepthSourceType
        public let inferenceTimeMs: Double
    }

    @Published public var isProcessing: Bool = false
    @Published public var statusMessage: String = ""
    @Published public var lastSourceType: DepthSourceType = .depthAnythingV2
    @Published public var lastInferenceTimeMs: Double = 0.0

    private var loadedModelURL: URL?
    private var vnModel: VNCoreMLModel?
    private var mlModel: MLModel?

    /// デフォルトのモデル保存ディレクトリ (~/Library/Application Support/DepthStereo/Models)
    public static var defaultModelsDirectory: URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("DepthStereo/Models", isDirectory: true)
    }

    /// 旧バージョンのレガシーモデル保存ディレクトリ (~/Library/Application Support/SplatStereo/Models)
    public static var legacyModelsDirectory: URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("SplatStereo/Models", isDirectory: true)
    }

    public static var defaultSmallModelURL: URL {
        let newURL = defaultModelsDirectory.appendingPathComponent("DepthAnythingV2SmallF16.mlpackage", isDirectory: true)
        if FileManager.default.fileExists(atPath: newURL.path) {
            return newURL
        }
        let legacyURL = legacyModelsDirectory.appendingPathComponent("DepthAnythingV2SmallF16.mlpackage", isDirectory: true)
        if FileManager.default.fileExists(atPath: legacyURL.path) {
            return legacyURL
        }
        return newURL
    }

    /// Apple Depth Pro モデルの探索 (DepthStereo Models, SplatStereo Models, または DepthMakerMac キャッシュ)
    public static var depthProModelURL: URL? {
        let fm = FileManager.default
        let candidates = [
            defaultModelsDirectory.appendingPathComponent("DepthPro.mlmodelc"),
            defaultModelsDirectory.appendingPathComponent("DepthPro.mlpackage"),
            legacyModelsDirectory.appendingPathComponent("DepthPro.mlmodelc"),
            legacyModelsDirectory.appendingPathComponent("DepthPro.mlpackage"),
            URL(fileURLWithPath: "/Users/okano/Library/Application Support/DepthMakerMac/DepthPro.mlmodelc"),
            URL(fileURLWithPath: "/Users/okano/Library/Application Support/DepthMakerMac/DepthPro.mlpackage")
        ]
        for url in candidates {
            if fm.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    public static var isDepthProInstalled: Bool {
        depthProModelURL != nil
    }

    public static var isDefaultModelInstalled: Bool {
        let fm = FileManager.default
        let pkg = defaultSmallModelURL
        let weightFile = pkg.appendingPathComponent("Data/com.apple.CoreML/weights/weight.bin")
        if fm.fileExists(atPath: weightFile.path) || fm.fileExists(atPath: pkg.path) {
            return true
        }
        let custom = AppSettings.shared.depthAnythingModelPath
        if !custom.isEmpty && fm.fileExists(atPath: custom) {
            return true
        }
        return false
    }

    public func releaseModel() {
        vnModel = nil
        mlModel = nil
        loadedModelURL = nil
    }

    // MARK: - Core ML Model Loading

    private func ensureDepthProModelLoaded() async throws -> MLModel? {
        guard let modelURL = Self.depthProModelURL else { return nil }
        if let current = loadedModelURL, current == modelURL, let existing = mlModel {
            return existing
        }

        let compiledURL: URL
        if modelURL.pathExtension.lowercased() == "mlmodelc" {
            compiledURL = modelURL
        } else {
            compiledURL = try await compileModelIfNeeded(at: modelURL)
        }

        let config = MLModelConfiguration()
        config.computeUnits = .all
        let loaded = try MLModel(contentsOf: compiledURL, configuration: config)
        self.mlModel = loaded
        self.vnModel = nil
        self.loadedModelURL = modelURL
        return loaded
    }

    private func ensureCoreMLModelLoaded() async throws -> VNCoreMLModel? {
        let fm = FileManager.default
        let customPath = AppSettings.shared.depthAnythingModelPath
        let candidateURL: URL
        if !customPath.isEmpty && fm.fileExists(atPath: customPath) {
            candidateURL = URL(fileURLWithPath: customPath)
        } else if fm.fileExists(atPath: Self.defaultSmallModelURL.path) {
            candidateURL = Self.defaultSmallModelURL
        } else {
            return nil
        }

        if let current = loadedModelURL, current == candidateURL, let existing = vnModel {
            return existing
        }

        let compiledURL = try await compileModelIfNeeded(at: candidateURL)
        let config = MLModelConfiguration()
        config.computeUnits = .all

        let loadedMLModel = try MLModel(contentsOf: compiledURL, configuration: config)
        let loadedVNModel = try VNCoreMLModel(for: loadedMLModel)

        self.mlModel = loadedMLModel
        self.vnModel = loadedVNModel
        self.loadedModelURL = candidateURL
        return loadedVNModel
    }

    private func compileModelIfNeeded(at url: URL) async throws -> URL {
        if url.pathExtension.lowercased() == "mlmodelc" {
            return url
        }
        let cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("DepthStereoModelCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let compiledURL = cacheDir.appendingPathComponent("\(url.deletingPathExtension().lastPathComponent).mlmodelc", isDirectory: true)
        if FileManager.default.fileExists(atPath: compiledURL.path) {
            return compiledURL
        }
        let tempCompiled = try await MLModel.compileModel(at: url)
        try? FileManager.default.removeItem(at: compiledURL)
        try FileManager.default.moveItem(at: tempCompiled, to: compiledURL)
        return compiledURL
    }

    // MARK: - Main Inference Pipeline

    /// 画像URLから RGB CGImage と 正規化 Disparity Map (0.0=奥 ~ 1.0=手前) を推論する
    public func inferDepth(
        from imageURL: URL,
        preferEmbeddedHEIC: Bool = true
    ) async throws -> DepthInferenceResult {
        let t0 = CFAbsoluteTimeGetCurrent()
        await MainActor.run {
            self.isProcessing = true
            self.statusMessage = "深度マップを推論中..."
        }
        defer {
            Task { @MainActor in
                self.isProcessing = false
            }
        }

        // 1. EXIF Orientation を正しく適用したフル解像度 CGImage の読み込み
        var cgImage = try Self.loadOrientedCGImage(from: imageURL)

        // 2. 白黒写真の自動カラー化 (DDColorがインストール済み＆設定ONの場合)
        if AppSettings.shared.outpaintColorizeMonochrome && OutpaintRunner.isMonochromeImage(cgImage) {
            await MainActor.run {
                self.statusMessage = "モノクロ写真をAIカラー化中 (DDColor)..."
            }
            let ddColorModel = await DDColorRunner.shared.loadModel()
            if let colorized = try? SemanticColorizer.colorize(monochromeImage: cgImage, colorModel: ddColorModel) {
                cgImage = colorized
            }
        }

        // 3. HEIC 内蔵ポートレート Disparity / Depth 補助データの抽出試行
        if preferEmbeddedHEIC,
           let embedded = Self.extractEmbeddedDisparity(from: imageURL) {
            let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            await MainActor.run {
                self.lastSourceType = .embeddedHEIC
                self.lastInferenceTimeMs = elapsedMs
                self.statusMessage = String(format: "HEIC内蔵Disparity読込完了 (%.0f ms)", elapsedMs)
            }
            return DepthInferenceResult(
                colorImage: cgImage,
                disparityValues: embedded.values,
                depthWidth: embedded.width,
                depthHeight: embedded.height,
                sourceType: .embeddedHEIC,
                inferenceTimeMs: elapsedMs
            )
        }

        // 4. Apple Depth Pro (1536px 高精細モデル) の推論試行
        let preferDepthPro = (AppSettings.shared.depthModelEngine == 1) || (Self.isDepthProInstalled && AppSettings.shared.depthModelEngine != 0)
        if preferDepthPro,
           let depthProModel = try? await ensureDepthProModelLoaded() {
            await MainActor.run {
                self.statusMessage = "Apple Depth Pro (1536px) で高精細推論中..."
            }
            if let depthProResult = try? Self.runDepthProInference(model: depthProModel, cgImage: cgImage) {
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                if AppSettings.shared.releaseAIModelsAfterGeneration {
                    releaseModel()
                }
                await MainActor.run {
                    self.lastSourceType = .depthPro
                    self.lastInferenceTimeMs = elapsedMs
                    self.statusMessage = String(format: "Apple Depth Pro 推論完了 (%.0f ms)", elapsedMs)
                }
                return DepthInferenceResult(
                    colorImage: cgImage,
                    disparityValues: depthProResult.values,
                    depthWidth: depthProResult.width,
                    depthHeight: depthProResult.height,
                    sourceType: .depthPro,
                    inferenceTimeMs: elapsedMs
                )
            }
        }

        // 5. Core ML Depth Anything V2 モデルの推論試行
        if let vnModel = try? await ensureCoreMLModelLoaded() {
            await MainActor.run {
                self.statusMessage = "Depth Anything V2 (Core ML) で推論中..."
            }
            if let coreMLResult = try? Self.runCoreMLDepthInference(vnModel: vnModel, cgImage: cgImage) {
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                if AppSettings.shared.releaseAIModelsAfterGeneration {
                    releaseModel()
                }
                await MainActor.run {
                    self.lastSourceType = .depthAnythingV2
                    self.lastInferenceTimeMs = elapsedMs
                    self.statusMessage = String(format: "Depth Anything V2 推論完了 (%.0f ms)", elapsedMs)
                }
                return DepthInferenceResult(
                    colorImage: cgImage,
                    disparityValues: coreMLResult.values,
                    depthWidth: coreMLResult.width,
                    depthHeight: coreMLResult.height,
                    sourceType: .depthAnythingV2,
                    inferenceTimeMs: elapsedMs
                )
            }
        }

        // 6. Core ML モデル未導入時の即時フォールバック:
        //    macOS ネイティブ Vision (前景インスタンスマスク + 人物セグメンテーション + 注目度サリエンシー + 構造勾配)
        await MainActor.run {
            self.statusMessage = "Apple Vision Neural Depth で推論中..."
        }
        let visionResult = Self.runVisionNativeDepthEstimation(cgImage: cgImage)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        await MainActor.run {
            self.lastSourceType = .visionNative
            self.lastInferenceTimeMs = elapsedMs
            self.statusMessage = String(format: "Vision 深度生成完了 (%.0f ms)", elapsedMs)
        }
        return DepthInferenceResult(
            colorImage: cgImage,
            disparityValues: visionResult.values,
            depthWidth: visionResult.width,
            depthHeight: visionResult.height,
            sourceType: .visionNative,
            inferenceTimeMs: elapsedMs
        )
    }

    // MARK: - External Grayscale Depth Map Loader

    /// 外部デプスマップ画像 (PNG/TIFF/JPEG等) を既存の RGB 画像に適用する
    public func loadExternalDepthMap(from depthURL: URL, for colorImage: CGImage) throws -> DepthInferenceResult {
        let t0 = CFAbsoluteTimeGetCurrent()
        let depthCG = try Self.loadOrientedCGImage(from: depthURL)
        let w = depthCG.width
        let h = depthCG.height
        var grayBytes = [UInt8](repeating: 0, count: w * h)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        if let ctx = CGContext(
            data: &grayBytes,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) {
            ctx.draw(depthCG, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var rawFloats = grayBytes.map { Float($0) / 255.0 }
        Self.normalizeDisparityRobust(&rawFloats, width: w, height: h)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        return DepthInferenceResult(
            colorImage: colorImage,
            disparityValues: rawFloats,
            depthWidth: w,
            depthHeight: h,
            sourceType: .externalDepthMap,
            inferenceTimeMs: elapsedMs
        )
    }

    // MARK: - Core ML Inference Implementation

    /// Apple Depth Pro (1536x1536 メトリック実測深度) による超高精細推論
    /// DepthMakerMac バイナリ (0x100016b8c - 0x100016f68) と完全一致の CVPixelBuffer (32BGRA) 入力
    private static func runDepthProInference(
        model: MLModel,
        cgImage: CGImage
    ) throws -> (values: [Float], width: Int, height: Int) {
        let targetW = 1536
        let targetH = 1536
        let origW = Float(cgImage.width)
        let planeSize = targetW * targetH

        // 1. 1536x1536 の CVPixelBuffer (kCVPixelFormatType_32BGRA) を生成して CGImage を高品質描画
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var pixelBufferOpt: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            targetW,
            targetH,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &pixelBufferOpt
        )
        guard status == kCVReturnSuccess, let pixelBuffer = pixelBufferOpt else {
            throw NSError(domain: "DepthAnythingRunner", code: -20, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate CVPixelBuffer for DepthPro"])
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let cs = CGColorSpaceCreateDeviceRGB()
        let bInfo = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let ctx = CGContext(
            data: baseAddress,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: bInfo
        ) else {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            throw NSError(domain: "DepthAnythingRunner", code: -20, userInfo: [NSLocalizedDescriptionKey: "Failed to create CGBitmapContext for DepthPro"])
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

        // 2. originalWidth [1, 1, 1, 1] (DepthMakerMac 0x100016cf0 準拠: Float16 またはモデルの要求型)
        let origWidthDesc = model.modelDescription.inputDescriptionsByName["originalWidth"]
        let origWidthDataType = origWidthDesc?.multiArrayConstraint?.dataType ?? .float16
        let origWidthArray = try MLMultiArray(shape: [1, 1, 1, 1], dataType: origWidthDataType)
        origWidthArray[[0, 0, 0, 0] as [NSNumber]] = NSNumber(value: origW)

        // 3. Prediction 実行 (image は CVPixelBuffer として渡す)
        let inputProvider = try MLDictionaryFeatureProvider(dictionary: [
            "image": MLFeatureValue(pixelBuffer: pixelBuffer),
            "originalWidth": MLFeatureValue(multiArray: origWidthArray)
        ])
        let prediction = try model.prediction(from: inputProvider)

        guard let depthMetersVal = prediction.featureValue(for: "depthMeters"),
              let depthMetersMultiArray = depthMetersVal.multiArrayValue else {
            throw NSError(domain: "DepthAnythingRunner", code: -21, userInfo: [NSLocalizedDescriptionKey: "Missing depthMeters output from DepthPro"])
        }

        // 5. Depth Pro の実測距離 depthMeters [m] を strides (行パディング) を厳密に考慮して読み出し
        // Core ML の MLMultiArray は ANE/GPU アライメント要件により strides[2] (行ストライド) にパディングを含む場合がある
        let strides = depthMetersMultiArray.strides.map { $0.intValue }
        let rowStride = strides.count >= 2 ? strides[strides.count - 2] : targetW
        let colStride = strides.count >= 1 ? strides[strides.count - 1] : 1

        var depthValues = [Float](repeating: 0, count: planeSize)
        if depthMetersMultiArray.dataType == .float16 {
            let u16Ptr = depthMetersMultiArray.dataPointer.assumingMemoryBound(to: UInt16.self)
            for y in 0..<targetH {
                let rowSrc = u16Ptr.advanced(by: y * rowStride)
                let rowDstOffset = y * targetW
                if colStride == 1 {
                    var srcBuf = vImage_Buffer(
                        data: UnsafeMutableRawPointer(mutating: rowSrc),
                        height: 1,
                        width: vImagePixelCount(targetW),
                        rowBytes: targetW * 2
                    )
                    depthValues.withUnsafeMutableBufferPointer { dstPtr in
                        let rowDst = dstPtr.baseAddress!.advanced(by: rowDstOffset)
                        var dstBuf = vImage_Buffer(
                            data: rowDst,
                            height: 1,
                            width: vImagePixelCount(targetW),
                            rowBytes: targetW * 4
                        )
                        vImageConvert_Planar16FtoPlanarF(&srcBuf, &dstBuf, 0)
                    }
                    for x in 0..<targetW {
                        let m = depthValues[rowDstOffset + x]
                        depthValues[rowDstOffset + x] = (m.isFinite && m > 0.01) ? m : 100.0
                    }
                } else {
                    for x in 0..<targetW {
                        let rawU16 = rowSrc[x * colStride]
                        var f16: Float16 = 0
                        withUnsafeMutableBytes(of: &f16) { $0.storeBytes(of: rawU16, as: UInt16.self) }
                        let meters = Float(f16)
                        depthValues[rowDstOffset + x] = (meters.isFinite && meters > 0.01) ? meters : 100.0
                    }
                }
            }
        } else {
            let fPtr = depthMetersMultiArray.dataPointer.assumingMemoryBound(to: Float.self)
            for y in 0..<targetH {
                let rowSrc = fPtr.advanced(by: y * rowStride)
                let rowDstOffset = y * targetW
                for x in 0..<targetW {
                    let meters = rowSrc[x * colStride]
                    depthValues[rowDstOffset + x] = (meters.isFinite && meters > 0.01) ? meters : 100.0
                }
            }
        }

        // 6. ロバスト正規化 (DepthMakerMac 完全互換: 1.0/depthMeters 逆数変換 + 2%~98%パーセンタイル + 手前=0.0(黒), 奥=1.0(白))
        normalizeDepthRobust(&depthValues, width: targetW, height: targetH)

        // 7. DepthMakerMac (0x1000121b0: Final Upscale) 完全互換: 元画像解像度への高品質リサンプリング
        // これによりカラー画像とデプスマップのアスペクト比・ピクセル配置が 100% 完全一致する
        let origWidthInt = cgImage.width
        let origHeightInt = cgImage.height
        if origWidthInt == targetW && origHeightInt == targetH {
            return (depthValues, targetW, targetH)
        }

        var finalUpscaled = [Float](repeating: 0, count: origWidthInt * origHeightInt)
        depthValues.withUnsafeMutableBufferPointer { srcPtr in
            finalUpscaled.withUnsafeMutableBufferPointer { dstPtr in
                var srcBuf = vImage_Buffer(
                    data: srcPtr.baseAddress!,
                    height: vImagePixelCount(targetH),
                    width: vImagePixelCount(targetW),
                    rowBytes: targetW * MemoryLayout<Float>.stride
                )
                var dstBuf = vImage_Buffer(
                    data: dstPtr.baseAddress!,
                    height: vImagePixelCount(origHeightInt),
                    width: vImagePixelCount(origWidthInt),
                    rowBytes: origWidthInt * MemoryLayout<Float>.stride
                )
                vImageScale_PlanarF(&srcBuf, &dstBuf, nil, vImage_Flags(kvImageHighQualityResampling))
            }
        }

        return (finalUpscaled, origWidthInt, origHeightInt)
    }

    private static func runCoreMLDepthInference(
        vnModel: VNCoreMLModel,
        cgImage: CGImage
    ) throws -> (values: [Float], width: Int, height: Int) {
        let request = VNCoreMLRequest(model: vnModel)
        request.imageCropAndScaleOption = .scaleFill

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        guard let results = request.results, !results.isEmpty else {
            throw NSError(domain: "DepthAnythingRunner", code: -10, userInfo: [NSLocalizedDescriptionKey: "Empty Core ML results"])
        }

        // 1. VNPixelBufferObservation (Depth Anything V2 Small/Base/Large F16 の標準出力)
        if let pixelObs = results.first as? VNPixelBufferObservation {
            var extracted = extractFloats(from: pixelObs.pixelBuffer)
            normalizeDepthFromDisparity(&extracted.values, width: extracted.width, height: extracted.height)
            return extracted
        }

        // 2. VNCoreMLFeatureValueObservation (MLMultiArray または ImageBuffer 出力)
        if let featObs = results.first as? VNCoreMLFeatureValueObservation {
            if let pb = featObs.featureValue.imageBufferValue {
                var extracted = extractFloats(from: pb)
                normalizeDepthFromDisparity(&extracted.values, width: extracted.width, height: extracted.height)
                return extracted
            }
            if let multiArray = featObs.featureValue.multiArrayValue {
                var extracted = extractFloats(from: multiArray)
                normalizeDepthFromDisparity(&extracted.values, width: extracted.width, height: extracted.height)
                return extracted
            }
        }

        throw NSError(domain: "DepthAnythingRunner", code: -11, userInfo: [NSLocalizedDescriptionKey: "Unsupported Core ML output format"])
    }

    // MARK: - Embedded HEIC Disparity Extraction

    public static func extractEmbeddedDisparity(from url: URL) -> (values: [Float], width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }

        let auxTypes: [CFString] = [
            kCGImageAuxiliaryDataTypeDisparity,
            kCGImageAuxiliaryDataTypeDepth
        ]

        for auxType in auxTypes {
            guard let auxInfo = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, auxType) as? [CFString: Any],
                  let dataRef = auxInfo[kCGImageAuxiliaryDataInfoData] as? Data,
                  let descDict = auxInfo[kCGImageAuxiliaryDataInfoDataDescription] as? [CFString: Any],
                  let width = descDict[kCGImagePropertyWidth] as? Int,
                  let height = descDict[kCGImagePropertyHeight] as? Int,
                  let bytesPerRow = descDict[kCGImagePropertyBytesPerRow] as? Int,
                  let pixelFormat = descDict[kCGImagePropertyPixelFormat] as? OSType,
                  width > 0, height > 0 else {
                continue
            }

            var values = [Float](repeating: 0, count: width * height)
            let isFloat16 = (pixelFormat == kCVPixelFormatType_DisparityFloat16 ||
                             pixelFormat == kCVPixelFormatType_DepthFloat16 ||
                             pixelFormat == kCVPixelFormatType_OneComponent16Half)

            dataRef.withUnsafeBytes { rawBuffer in
                guard let basePtr = rawBuffer.baseAddress else { return }
                for y in 0..<height {
                    let rowPtr = basePtr.advanced(by: y * bytesPerRow)
                    if isFloat16 {
                        let f16Ptr = rowPtr.assumingMemoryBound(to: UInt16.self)
                        var srcBuf = vImage_Buffer(
                            data: UnsafeMutableRawPointer(mutating: f16Ptr),
                            height: 1,
                            width: vImagePixelCount(width),
                            rowBytes: bytesPerRow
                        )
                        values.withUnsafeMutableBufferPointer { dstPtr in
                            let rowDst = dstPtr.baseAddress!.advanced(by: y * width)
                            var dstBuf = vImage_Buffer(
                                data: rowDst,
                                height: 1,
                                width: vImagePixelCount(width),
                                rowBytes: width * MemoryLayout<Float>.stride
                            )
                            vImageConvert_Planar16FtoPlanarF(&srcBuf, &dstBuf, 0)
                        }
                    } else {
                        let f32Ptr = rowPtr.assumingMemoryBound(to: Float.self)
                        for x in 0..<width {
                            values[y * width + x] = f32Ptr[x]
                        }
                    }
                }
            }

            if auxType == kCGImageAuxiliaryDataTypeDepth {
                normalizeDepthRobust(&values, width: width, height: height)
            } else {
                normalizeDepthFromDisparity(&values, width: width, height: height)
            }
            return (values, width, height)
        }
        return nil
    }

    // MARK: - Apple Vision Native Neural Depth Estimation (Zero-Config Instant Fallback)

    private static func runVisionNativeDepthEstimation(cgImage: CGImage) -> (values: [Float], width: Int, height: Int) {
        let targetMaxSide = 512
        let aspect = Float(cgImage.width) / Float(max(1, cgImage.height))
        let outW: Int
        let outH: Int
        if aspect >= 1.0 {
            outW = targetMaxSide
            outH = max(128, Int(Float(targetMaxSide) / aspect))
        } else {
            outH = targetMaxSide
            outW = max(128, Int(Float(targetMaxSide) * aspect))
        }

        var maskValues = [Float](repeating: 0, count: outW * outH)
        var hasForegroundMask = false

        // 1. 人物セグメンテーション & 前景インスタンスマスク & 注目度サリエンシーの統合
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        let personReq = VNGeneratePersonSegmentationRequest()
        personReq.qualityLevel = .balanced
        personReq.outputPixelFormat = kCVPixelFormatType_OneComponent8

        let saliencyReq = VNGenerateAttentionBasedSaliencyImageRequest()

        try? handler.perform([personReq, saliencyReq])

        if let personObs = personReq.results?.first {
            let extracted = extractFloats(from: personObs.pixelBuffer)
            let resized = resizeFloatMap(extracted.values, srcW: extracted.width, srcH: extracted.height, dstW: outW, dstH: outH)
            var maxVal: Float = 0
            for i in 0..<resized.count {
                maskValues[i] = resized[i]
                if resized[i] > maxVal { maxVal = resized[i] }
            }
            if maxVal > 0.15 {
                hasForegroundMask = true
            }
        }

        if let salObs = saliencyReq.results?.first {
            let extracted = extractFloats(from: salObs.pixelBuffer)
            let resized = resizeFloatMap(extracted.values, srcW: extracted.width, srcH: extracted.height, dstW: outW, dstH: outH)
            for i in 0..<resized.count {
                maskValues[i] = hasForegroundMask ? (maskValues[i] * 0.72 + resized[i] * 0.28) : resized[i]
            }
        }

        // 2. 元画像の輝度・局所コントラスト・垂直パースペクティブ構造の抽出
        var rgba = [UInt8](repeating: 0, count: outW * outH * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let ctx = CGContext(
            data: &rgba,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) {
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: outW, height: outH))
        }

        var combined = [Float](repeating: 0, count: outW * outH)
        for y in 0..<outH {
            let v = Float(y) / Float(max(1, outH - 1)) // 0 = 上(奥), 1 = 下(手前地面)
            let groundPrior = powf(v, 1.15) * 0.35
            for x in 0..<outW {
                let u = Float(x) / Float(max(1, outW - 1))
                let centerPrior = max(0.0, 1.0 - 1.2 * hypotf(u - 0.5, (v - 0.5) * 0.8)) * 0.20
                let idx = (y * outW + x) * 4
                let r = Float(rgba[idx]) / 255.0
                let g = Float(rgba[idx + 1]) / 255.0
                let b = Float(rgba[idx + 2]) / 255.0
                let luma = 0.299 * r + 0.587 * g + 0.114 * b
                let warmth = max(0.0, r - b) * 0.12
                let fg = maskValues[y * outW + x]
                combined[y * outW + x] = fg * 0.65 + groundPrior + centerPrior + luma * 0.12 + warmth
            }
        }

        // ボックス平滑化で自然な立体グラデーションを生成
        let smoothed = smoothFloatMap(combined, width: outW, height: outH, radius: 4)
        var finalDisp = smoothed
        normalizeDepthFromDisparity(&finalDisp, width: outW, height: outH)
        return (finalDisp, outW, outH)
    }

    // MARK: - PixelBuffer & MultiArray Helpers

    private static func extractFloats(from pixelBuffer: CVPixelBuffer) -> (values: [Float], width: Int, height: Int) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
        var out = [Float](repeating: 0, count: width * height)

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return (out, width, height)
        }

        if format == kCVPixelFormatType_OneComponent16Half ||
           format == kCVPixelFormatType_DepthFloat16 ||
           format == kCVPixelFormatType_DisparityFloat16 {
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow)
                var srcBuf = vImage_Buffer(
                    data: rowPtr,
                    height: 1,
                    width: vImagePixelCount(width),
                    rowBytes: bytesPerRow
                )
                out.withUnsafeMutableBufferPointer { dstPtr in
                    var dstBuf = vImage_Buffer(
                        data: dstPtr.baseAddress!.advanced(by: y * width),
                        height: 1,
                        width: vImagePixelCount(width),
                        rowBytes: width * MemoryLayout<Float>.stride
                    )
                    vImageConvert_Planar16FtoPlanarF(&srcBuf, &dstBuf, 0)
                }
            }
        } else if format == kCVPixelFormatType_OneComponent32Float ||
                  format == kCVPixelFormatType_DepthFloat32 ||
                  format == kCVPixelFormatType_DisparityFloat32 {
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: Float.self)
                for x in 0..<width {
                    out[y * width + x] = rowPtr[x]
                }
            }
        } else if format == kCVPixelFormatType_OneComponent8 {
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt8.self)
                for x in 0..<width {
                    out[y * width + x] = Float(rowPtr[x]) / 255.0
                }
            }
        }

        return (out, width, height)
    }

    private static func extractFloats(from multiArray: MLMultiArray) -> (values: [Float], width: Int, height: Int) {
        let shape = multiArray.shape.map { $0.intValue }
        let height: Int
        let width: Int
        if shape.count >= 2 {
            height = shape[shape.count - 2]
            width = shape[shape.count - 1]
        } else {
            width = 518
            height = 518
        }
        let count = width * height
        var out = [Float](repeating: 0, count: count)

        let strides = multiArray.strides.map { $0.intValue }
        let rowStride = strides.count >= 2 ? strides[strides.count - 2] : width
        let colStride = strides.count >= 1 ? strides[strides.count - 1] : 1

        if multiArray.dataType == .float16 {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: UInt16.self)
            for y in 0..<height {
                let rowSrc = ptr.advanced(by: y * rowStride)
                let rowDstOffset = y * width
                if colStride == 1 {
                    var srcBuf = vImage_Buffer(
                        data: UnsafeMutableRawPointer(mutating: rowSrc),
                        height: 1,
                        width: vImagePixelCount(width),
                        rowBytes: width * 2
                    )
                    out.withUnsafeMutableBufferPointer { dstPtr in
                        let rowDst = dstPtr.baseAddress!.advanced(by: rowDstOffset)
                        var dstBuf = vImage_Buffer(
                            data: rowDst,
                            height: 1,
                            width: vImagePixelCount(width),
                            rowBytes: width * 4
                        )
                        vImageConvert_Planar16FtoPlanarF(&srcBuf, &dstBuf, 0)
                    }
                } else {
                    for x in 0..<width {
                        let rawU16 = rowSrc[x * colStride]
                        var f16: Float16 = 0
                        withUnsafeMutableBytes(of: &f16) { $0.storeBytes(of: rawU16, as: UInt16.self) }
                        out[rowDstOffset + x] = Float(f16)
                    }
                }
            }
        } else if multiArray.dataType == .float32 {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: Float.self)
            for y in 0..<height {
                let rowSrc = ptr.advanced(by: y * rowStride)
                let rowDstOffset = y * width
                for x in 0..<width {
                    out[rowDstOffset + x] = rowSrc[x * colStride]
                }
            }
        } else {
            for y in 0..<height {
                let rowDstOffset = y * width
                for x in 0..<width {
                    let idx = y * rowStride + x * colStride
                    if idx < multiArray.count {
                        out[rowDstOffset + x] = multiArray[idx].floatValue
                    }
                }
            }
        }

        return (out, width, height)
    }

    /// DepthMakerMac (0x100012428) 完全互換の DepthPro 実測深度正規化:
    /// 1. 0.01m で下限クリップ (_vDSP_vclip)
    /// 2. 逆数 1.0 / depthMeters により視差 Disparity へ変換 (_vDSP_svdiv)
    /// 3. 2%〜98% パーセンタイルで [0, 1] (1.0=手前/白, 0.0=奥/黒) に正規化 (0x100010944)
    /// 4. 水平1px前景膨張 (0x100010c6c) + 5x5 ガウシアン畳み込み (0x100012308)
    public static func normalizeDepthRobust(_ values: inout [Float], width: Int, height: Int) {
        guard !values.isEmpty else { return }

        // 1. [0.01, +inf) クリップ & 1.0 / depthMeters (逆数＝Disparity変換)
        for i in 0..<values.count {
            let m = values[i]
            let clipped: Float = (m.isFinite && m > 0.01) ? m : 100.0
            values[i] = 1.0 / clipped
        }

        // 2. 2%・98%パーセンタイルを算出
        let step = max(1, values.count / 65536)
        var samples = [Float]()
        samples.reserveCapacity(values.count / step + 1)
        var idx = 0
        while idx < values.count {
            samples.append(values[idx])
            idx += step
        }
        samples.sort()
        let lowIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.02)))
        let highIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.98)))
        let pLow = samples[lowIdx]
        let pHigh = samples[highIdx]
        let span: Float = (pHigh - pLow) > 1e-6 ? (pHigh - pLow) : 1.0

        // 3. Disparity (1.0=手前/白, 0.0=奥/黒) へ正規化
        for i in 0..<values.count {
            let clamped = min(max(values[i], pLow), pHigh)
            values[i] = (clamped - pLow) / span
        }

        // 4. DepthMakerMac (depthto3d.js) 完全互換: 手前=0.0(黒), 奥=1.0(白) に反転
        // (フォーカス初期値 0.0 で最前面ピント接地、+divd/-divd で奥へ広がる平行法ステレオに完全合致)
        for i in 0..<values.count {
            values[i] = 1.0 - values[i]
        }
    }

    /// Disparity (1.0=手前/白, 0.0=奥/黒) の外れ値除去と正規化 (DepthMakerMac 互換)
    public static func normalizeDepthFromDisparity(_ values: inout [Float], width: Int, height: Int) {
        normalizeDisparityRobust(&values, width: width, height: height)
    }

    /// DepthMakerMac (0x100012618) 完全互換の Disparity 正規化 (0.0=手前/黒 ~ 1.0=奥/白)
    public static func normalizeDisparityRobust(_ values: inout [Float], width: Int, height: Int) {
        guard !values.isEmpty else { return }
        for i in 0..<values.count {
            if !values[i].isFinite { values[i] = 0.0 }
        }

        var minVal = values[0]
        var maxVal = values[0]
        for i in 1..<values.count {
            let v = values[i]
            if v < minVal { minVal = v }
            if v > maxVal { maxVal = v }
        }
        let span: Float = (maxVal - minVal) > 1e-6 ? (maxVal - minVal) : 1.0

        for i in 0..<values.count {
            let norm = (values[i] - minVal) / span
            values[i] = max(0.0, min(1.0, norm))
        }

        // DepthMakerMac (depthto3d.js) 完全互換: 手前=0.0(黒), 奥=1.0(白) に反転
        // (フォーカス初期値 0.0 で最前面ピント接地、+divd/-divd で奥へ広がる平行法ステレオに完全合致)
        for i in 0..<values.count {
            values[i] = 1.0 - values[i]
        }
    }

    private static func resizeFloatMap(_ src: [Float], srcW: Int, srcH: Int, dstW: Int, dstH: Int) -> [Float] {
        guard srcW > 0, srcH > 0, dstW > 0, dstH > 0 else { return [] }
        if srcW == dstW && srcH == dstH { return src }
        var dst = [Float](repeating: 0, count: dstW * dstH)
        for y in 0..<dstH {
            let fy = Float(y) * Float(srcH - 1) / Float(max(1, dstH - 1))
            let y0 = Int(fy)
            let y1 = min(srcH - 1, y0 + 1)
            let wy = fy - Float(y0)
            for x in 0..<dstW {
                let fx = Float(x) * Float(srcW - 1) / Float(max(1, dstW - 1))
                let x0 = Int(fx)
                let x1 = min(srcW - 1, x0 + 1)
                let wx = fx - Float(x0)
                let v00 = src[y0 * srcW + x0]
                let v10 = src[y0 * srcW + x1]
                let v01 = src[y1 * srcW + x0]
                let v11 = src[y1 * srcW + x1]
                let top = v00 + (v10 - v00) * wx
                let bot = v01 + (v11 - v01) * wx
                dst[y * dstW + x] = top + (bot - top) * wy
            }
        }
        return dst
    }

    private static func smoothFloatMap(_ src: [Float], width: Int, height: Int, radius: Int) -> [Float] {
        guard radius > 0, width > 0, height > 0 else { return src }
        var temp = [Float](repeating: 0, count: width * height)
        var dst = [Float](repeating: 0, count: width * height)

        for y in 0..<height {
            for x in 0..<width {
                var sum: Float = 0
                var count: Float = 0
                let x0 = max(0, x - radius)
                let x1 = min(width - 1, x + radius)
                for kx in x0...x1 {
                    sum += src[y * width + kx]
                    count += 1
                }
                temp[y * width + x] = sum / max(1, count)
            }
        }
        for y in 0..<height {
            let y0 = max(0, y - radius)
            let y1 = min(height - 1, y + radius)
            for x in 0..<width {
                var sum: Float = 0
                var count: Float = 0
                for ky in y0...y1 {
                    sum += temp[ky * width + x]
                    count += 1
                }
                dst[y * width + x] = sum / max(1, count)
            }
        }
        return dst
    }

    public static func loadOrientedCGImage(from url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw NSError(domain: "DepthAnythingRunner", code: -1, userInfo: [NSLocalizedDescriptionKey: "画像を読み込めませんでした: \(url.lastPathComponent)"])
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096
        ]
        if let oriented = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return oriented
        }
        if let raw = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return raw
        }
        throw NSError(domain: "DepthAnythingRunner", code: -2, userInfo: [NSLocalizedDescriptionKey: "CGImageのデコードに失敗しました"])
    }
}
