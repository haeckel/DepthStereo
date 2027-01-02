import Foundation
import CoreML
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import AppKit
import Accelerate
import Metal
import MetalPerformanceShaders
import StereoStudioCore

/// Depth Anything V2 (Core ML) ＆ HEIC補助深度 ＆ Apple Vision ネイティブ深度推論ランナー
/// 1枚の2D画像から高精度な正規化 Disparity Map (0.0=奥 ~ 1.0=手前) と RGB CGImage を高速生成する。
public final class DepthAnythingRunner: ObservableObject {

    public static let shared = DepthAnythingRunner()

    public enum DepthSourceType: String, Sendable {
        case depthPro = "Apple Depth Pro (1536px)"
        case depthPro2Small = "Apple Depth Pro 2 Small (Core ML)"
        case depthPro2Base = "Apple Depth Pro 2 Base (Core ML)"
        case depthPro2Large = "Apple Depth Pro 2 Large (Core ML)"
        case depthPro2Huge = "Apple Depth Pro 2 H+ (Core ML)"
        case depthAnythingV2 = "Depth Anything V2 (Core ML)"
        case depthAnythingV3 = "Depth Anything 3 Mono-Large (504px)"
        case depthAnythingV2Large = "Depth Anything V2 Large (518px)"
        case moge2ViTB = "MoGe-2 ViT-B Normal (504px)"
        case moge2ViTL = "MoGe-2 ViT-L Normal (1104px)"
        case embeddedHEIC = "HEIC Portrait Disparity"
        case visionNative = "Apple Vision Neural Depth"
        case externalDepthMap = "External Depth Map"
        case waftStereoMPO = "WAFT-Stereo (2視点・MPO)"
        case waftStereoSBS = "WAFT-Stereo (2視点・SBS)"
        case waftStereoSpatialHEIC = "WAFT-Stereo (空間写真)"

        public var isWAFTStereo: Bool {
            self == .waftStereoMPO || self == .waftStereoSBS || self == .waftStereoSpatialHEIC
        }
    }

    /// インスペクタ右下のステータスランプ色種別
    public enum DepthEngineStatusTone: Equatable, Sendable {
        case active
        case activeBlue
        case restored
        case waft
        case fallback
        case visionOnly
    }

    /// 実稼働ソース (`lastSourceType`) を厳密に反映したステータス表示モデル
    public struct DepthEngineStatusDisplay: Equatable, Sendable {
        public let tone: DepthEngineStatusTone
        public let text: String
    }

    /// 選択エンジンと実稼働ソース (`lastSourceType`) から右下ステータス表示を解決する
    public static func resolveEngineStatus(
        selectedEngine: DepthEngine,
        isSelectedInstalled: Bool,
        isAnyInstalled: Bool,
        hasActiveDepth: Bool,
        isRestoredFromProject: Bool,
        lastSourceType: DepthSourceType
    ) -> DepthEngineStatusDisplay {
        if isRestoredFromProject {
            if lastSourceType.isWAFTStereo {
                return DepthEngineStatusDisplay(
                    tone: .waft,
                    text: String(format: NSLocalizedString("depth_source_waft_format", comment: ""), lastSourceType.rawValue)
                )
            }
            return DepthEngineStatusDisplay(
                tone: .restored,
                text: String(format: NSLocalizedString("depth_engine_status_restored_format", comment: ""), lastSourceType.rawValue)
            )
        }

        if hasActiveDepth {
            if lastSourceType.isWAFTStereo {
                return DepthEngineStatusDisplay(
                    tone: .waft,
                    text: String(format: NSLocalizedString("depth_source_waft_format", comment: ""), lastSourceType.rawValue)
                )
            }
            if lastSourceType == .embeddedHEIC || lastSourceType == .externalDepthMap {
                return DepthEngineStatusDisplay(
                    tone: .waft,
                    text: String(format: NSLocalizedString("depth_engine_status_external_active_format", comment: ""), lastSourceType.rawValue)
                )
            }
            if lastSourceType == selectedEngine.sourceType {
                return DepthEngineStatusDisplay(
                    tone: selectedEngine == .depthPro ? .activeBlue : .active,
                    text: String(format: NSLocalizedString("depth_engine_status_active_format", comment: ""), selectedEngine.shortLabel)
                )
            }
            if !isSelectedInstalled {
                return DepthEngineStatusDisplay(
                    tone: .fallback,
                    text: String(format: NSLocalizedString("depth_engine_status_not_installed_active_format", comment: ""), selectedEngine.shortLabel, lastSourceType.rawValue)
                )
            }
            return DepthEngineStatusDisplay(
                tone: .fallback,
                text: String(format: NSLocalizedString("depth_engine_status_fallback_active_format", comment: ""), lastSourceType.rawValue, selectedEngine.shortLabel)
            )
        }

        if isSelectedInstalled {
            return DepthEngineStatusDisplay(
                tone: selectedEngine == .depthPro ? .activeBlue : .active,
                text: String(format: NSLocalizedString("depth_engine_status_ready_format", comment: ""), selectedEngine.shortLabel)
            )
        }
        if isAnyInstalled {
            return DepthEngineStatusDisplay(
                tone: .fallback,
                text: String(format: NSLocalizedString("depth_engine_status_not_installed_fallback_format", comment: ""), selectedEngine.shortLabel)
            )
        }
        return DepthEngineStatusDisplay(
            tone: .visionOnly,
            text: NSLocalizedString("depth_engine_status_vision_native", comment: "")
        )
    }

    /// 選択可能な単眼深度推定AIエンジン種別
    public enum DepthEngine: Int, CaseIterable, Identifiable, Sendable {
        case depthAnythingV2Small = 0
        case depthPro = 1
        case depthAnythingV3Mono = 2
        case depthAnythingV2Large = 3
        case moge2ViTB = 4
        case moge2ViTL = 5
        case depthPro2Small = 7
        case depthPro2Base = 8
        case depthPro2Large = 9
        case depthPro2Huge = 10

        public var id: Int { rawValue }

        public var shortLabel: String {
            switch self {
            case .depthAnythingV2Small: return "⚡️ DAv2 Small (518px)"
            case .depthPro:             return "💎 Depth Pro (1536px)"
            case .depthPro2Small:        return "✨ Depth Pro 2 S (高速)"
            case .depthPro2Base:         return "✨ Depth Pro 2 B (標準)"
            case .depthPro2Large:        return "💎 Depth Pro 2 L (高精細)"
            case .depthPro2Huge:         return "👑 Depth Pro 2 H+ (最高峰)"
            case .depthAnythingV3Mono:  return "🌊 DA3 Mono-Large (504px)"
            case .depthAnythingV2Large: return "🌊 DAv2 Large (518px)"
            case .moge2ViTB:            return "🧭 MoGe-2 ViT-B Normal (504px)"
            case .moge2ViTL:            return "🧭 MoGe-2 ViT-L Normal (1104px)"
            }
        }

        public var displayName: String {
            switch self {
            case .depthAnythingV2Small: return "Depth Anything V2 Small (518px・超高速)"
            case .depthPro:             return "Apple Depth Pro (1536px・極細毛髪境界)"
            case .depthPro2Small:        return "Apple Depth Pro 2 Small (854x480・超高速/動画安定)"
            case .depthPro2Base:         return "Apple Depth Pro 2 Base (854x480・バランス/動画安定)"
            case .depthPro2Large:        return "Apple Depth Pro 2 Large (854x480・超高精細/動画安定)"
            case .depthPro2Huge:         return "Apple Depth Pro 2 H+ (854x480・フラッグシップ最高精度)"
            case .depthAnythingV3Mono:  return "Depth Anything 3 Mono-Large (504px・次世代高安定)"
            case .depthAnythingV2Large: return "Depth Anything V2 Large (518px・高精細相対)"
            case .moge2ViTB:            return "MoGe-2 ViT-B Normal (504px・メトリック幾何+法線)"
            case .moge2ViTL:            return "MoGe-2 ViT-L Normal (1104px・最高精度3D幾何+法線)"
            }
        }

        public var badgeSummary: String {
            switch self {
            case .depthAnythingV2Small: return "約50MB · ピーク180MB · Apache 2.0 · 相対視差"
            case .depthPro:             return "約1.9GB · ピーク2.2GB · Apple AMLR · 実寸深度"
            case .depthPro2Small:        return "約51MB · ピーク1.5GB · Apple AMLR · 動画一貫性+実寸深度"
            case .depthPro2Base:         return "約188MB · ピーク2.5GB · Apple AMLR · 動画一貫性+実寸深度"
            case .depthPro2Large:        return "約891MB · ピーク4.0GB · Apple AMLR · 最高峰境界+動画一貫性"
            case .depthPro2Huge:         return "約1.6GB · ピーク6.0GB · Apple AMLR · 最上位H+境界+動画一貫性"
            case .depthAnythingV3Mono:  return "約670MB · ピーク1.1GB · Apache 2.0 · 直接深度+滑らか面"
            case .depthAnythingV2Large: return "約670MB · ピーク1.1GB · CC-BY-NC 4.0 · DINOv2-L視差"
            case .moge2ViTB:            return "約190MB · ピーク500MB · MIT (商用可) · 深度+法線+空マスク"
            case .moge2ViTL:            return "約690MB · ピーク1.3GB · MIT (商用可) · 1104px 3D点群+法線+空マスク"
            }
        }

        public var sourceType: DepthSourceType {
            switch self {
            case .depthAnythingV2Small: return .depthAnythingV2
            case .depthPro:             return .depthPro
            case .depthPro2Small:        return .depthPro2Small
            case .depthPro2Base:         return .depthPro2Base
            case .depthPro2Large:        return .depthPro2Large
            case .depthPro2Huge:         return .depthPro2Huge
            case .depthAnythingV3Mono:  return .depthAnythingV3
            case .depthAnythingV2Large: return .depthAnythingV2Large
            case .moge2ViTB:            return .moge2ViTB
            case .moge2ViTL:            return .moge2ViTL
            }
        }

        public var isMoGeEngine: Bool {
            self == .moge2ViTB || self == .moge2ViTL
        }

        public var isDepthPro2Engine: Bool {
            self == .depthPro2Small || self == .depthPro2Base || self == .depthPro2Large || self == .depthPro2Huge
        }

        /// Hugging Face プライマリリポジトリ ID
        public var huggingFaceRepoId: String {
            candidateHuggingFaceRepos.first ?? "apple/coreml-depth-anything-v2-small"
        }

        /// Hugging Face 候補リポジトリ ID リスト（プライマリ失敗時に順番にフォールバック試行）
        public var candidateHuggingFaceRepos: [String] {
            switch self {
            case .depthAnythingV2Small:
                return [
                    "apple/coreml-depth-anything-v2-small",
                    "LloydAI/DepthAnything_v2-Small-CoreML"
                ]
            case .depthPro:
                return [
                    "coreml-projects/DepthPro-coreml",
                    "KeighBee/coreml-DepthPro"
                ]
            case .depthPro2Small, .depthPro2Base, .depthPro2Large, .depthPro2Huge:
                return [
                    "apple/DepthPro2-coreml"
                ]
            case .depthAnythingV3Mono:
                return [
                    "sdkv2/DepthAnythingV3Mono-CoreML",
                    "Merlef/DA3Mono-LARGE-CoreML",
                    "mlboydaisuke/Depth-Anything-3-Base-CoreML"
                ]
            case .depthAnythingV2Large:
                return [
                    "LloydAI/DepthAnything_v2-Large-CoreML",
                    "mrgnw/depth-anything-v2-coreml",
                    "sdkv2/DA3-LARGE-CoreML"
                ]
            case .moge2ViTB:
                return [
                    "mlboydaisuke/MoGe-2-ViT-B-CoreML",
                    "ebowwa/moge-2-vits-normal-coreml"
                ]
            case .moge2ViTL:
                return [
                    "Kaziko/moge-2-vitl-normal-coreml",
                    "mlboydaisuke/MoGe-2-ViT-B-CoreML"
                ]
            }
        }

        /// ローカル保存時のプライマリ .mlpackage ディレクトリ名
        public var primaryPackageName: String {
            switch self {
            case .depthAnythingV2Small: return "DepthAnythingV2SmallF16.mlpackage"
            case .depthPro:             return "DepthPro.mlpackage"
            case .depthPro2Small:        return "depthpro2-s_w4.mlpackage"
            case .depthPro2Base:         return "depthpro2-b_w4.mlpackage"
            case .depthPro2Large:        return "depthpro2-l_w4.mlpackage"
            case .depthPro2Huge:         return "depthpro2-h_w4.mlpackage"
            case .depthAnythingV3Mono:  return "DepthAnythingV3Mono.mlpackage"
            case .depthAnythingV2Large: return "DepthAnything_v2_large.mlpackage"
            case .moge2ViTB:            return "MoGe2_ViTB_Normal_504.mlpackage"
            case .moge2ViTL:            return "moge2-vitl-normal-mixed.mlpackage"
            }
        }

        /// ZIP アーカイブ形式で配布されている場合のファイル名（nil なら通常のディレクトリツリー取得）
        public var remoteZipFileName: String? {
            switch self {
            case .moge2ViTL:
                return "moge2-vitl-normal-mixed.mlpackage.zip"
            default:
                return nil
            }
        }

        /// ローカル検索時の候補ファイル名リスト (.mlmodelc キャッシュおよび互換パッケージ名)
        public var candidateFileNames: [String] {
            switch self {
            case .depthAnythingV2Small:
                return [
                    "DepthAnythingV2SmallF16.mlmodelc",
                    "DepthAnythingV2SmallF16.mlpackage"
                ]
            case .depthPro:
                return [
                    "DepthPro.mlmodelc",
                    "DepthPro.mlpackage"
                ]
            case .depthPro2Small:
                return [
                    "depthpro2-s_w4.mlmodelc",
                    "depthpro2-s_w4.mlpackage"
                ]
            case .depthPro2Base:
                return [
                    "depthpro2-b_w4.mlmodelc",
                    "depthpro2-b_w4.mlpackage"
                ]
            case .depthPro2Large:
                return [
                    "depthpro2-l_w4.mlmodelc",
                    "depthpro2-l_w4.mlpackage"
                ]
            case .depthPro2Huge:
                return [
                    "depthpro2-h_w4.mlmodelc",
                    "depthpro2-h_w4.mlpackage"
                ]
            case .depthAnythingV3Mono:
                return [
                    "DepthAnythingV3Mono.mlmodelc",
                    "DepthAnythingV3Mono.mlpackage",
                    "DepthAnythingV3_base_504.mlmodelc",
                    "DepthAnythingV3_base_504.mlpackage",
                    "DepthAnythingV3_small_504.mlmodelc",
                    "DepthAnythingV3_small_504.mlpackage"
                ]
            case .depthAnythingV2Large:
                return [
                    "DepthAnything_v2_large.mlmodelc",
                    "DepthAnything_v2_large.mlpackage",
                    "DepthAnythingV2LargeF16.mlmodelc",
                    "DepthAnythingV2LargeF16.mlpackage",
                    "DepthAnythingV2BaseF16.mlmodelc",
                    "DepthAnythingV2BaseF16.mlpackage"
                ]
            case .moge2ViTB:
                return [
                    "MoGe2_ViTB_Normal_504.mlmodelc",
                    "MoGe2_ViTB_Normal_504.mlpackage",
                    "moge_vits_normal.mlmodelc",
                    "moge_vits_normal.mlpackage"
                ]
            case .moge2ViTL:
                return [
                    "moge2-vitl-normal-mixed.mlmodelc",
                    "moge2-vitl-normal-mixed.mlpackage",
                    "MoGe2_ViTL_Normal.mlmodelc",
                    "MoGe2_ViTL_Normal.mlpackage"
                ]
            }
        }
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
    @Published public var isRestoredFromProject: Bool = false

    private struct CachedDepthState {
        let imageFileName: String
        let nativeValues: [Float]
        let nativeWidth: Int
        let nativeHeight: Int
        let sourceType: DepthSourceType
        var encodedPNGData: Data?
        var colorImage: CGImage?
        var imageURL: URL?
    }

    private var cachedDepthState: CachedDepthState?
    private var pendingRestoredDepth: (imageFileName: String, pngData: Data, sourceType: DepthSourceType)?
    private let stateLock = NSLock()
    private var depthPro2State: Any? = nil

    public var hasPendingRestoredDepth: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pendingRestoredDepth != nil
    }

    /// プロジェクトファイル (.dstereo) から読み込んだ保存済みデプスマップを次回ロード用にセットする
    public func prepareRestoredProjectDepth(pngData: Data, sourceTypeRaw: String?, imageFileName: String) {
        let resolvedSource = DepthSourceType(rawValue: sourceTypeRaw ?? "") ?? .depthPro
        stateLock.withLock {
            pendingRestoredDepth = (imageFileName: imageFileName, pngData: pngData, sourceType: resolvedSource)
        }
    }

    private func takePendingRestoredDepth(for imageFileName: String) -> (imageFileName: String, pngData: Data, sourceType: DepthSourceType)? {
        stateLock.withLock {
            guard let pending = pendingRestoredDepth, pending.imageFileName == imageFileName else {
                return nil
            }
            pendingRestoredDepth = nil
            return pending
        }
    }

    private func updateCachedDepthState(_ state: CachedDepthState) {
        stateLock.withLock {
            cachedDepthState = state
        }
    }

    /// 保存済みデプスマップの復元予約およびキャッシュをクリアする（再推論や新規画像ドロップ時）
    public func clearRestoredProjectDepth() {
        stateLock.withLock {
            pendingRestoredDepth = nil
            cachedDepthState = nil
        }
        if Thread.isMainThread {
            self.isRestoredFromProject = false
        } else {
            DispatchQueue.main.async {
                self.isRestoredFromProject = false
            }
        }
    }

    /// プロジェクト保存用に現在表示中の画像のデプスマップ (16-bit Grayscale PNG) と推論エンジン種別を取得する
    public func projectDepthPayload(for modelURL: URL) -> (pngData: Data, sourceType: String)? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard var state = cachedDepthState,
              state.imageFileName == modelURL.lastPathComponent else {
            return nil
        }
        if let existingPNG = state.encodedPNGData {
            return (existingPNG, state.sourceType.rawValue)
        }
        guard let pngData = Self.encodeDisparityTo16BitPNG(
            values: state.nativeValues,
            width: state.nativeWidth,
            height: state.nativeHeight
        ) else {
            return nil
        }
        state.encodedPNGData = pngData
        cachedDepthState = state
        return (pngData, state.sourceType.rawValue)
    }

    /// 現在ロードされている元画像の最高精度デプスマップ (16-bit Grayscale PNG) と推奨ファイル名を取得する
    public func currentDepth16BitPNG() -> (pngData: Data, suggestedFileName: String)? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard var state = cachedDepthState else { return nil }
        let pngData: Data
        if let existing = state.encodedPNGData {
            pngData = existing
        } else if let generated = Self.encodeDisparityTo16BitPNG(
            values: state.nativeValues,
            width: state.nativeWidth,
            height: state.nativeHeight
        ) {
            state.encodedPNGData = generated
            cachedDepthState = state
            pngData = generated
        } else {
            return nil
        }
        let baseName = (state.imageFileName as NSString).deletingPathExtension
        let outputName = "\(baseName)_depth.png"
        return (pngData, outputName)
    }

    /// 現在ロードされている元画像とデプスマップを左右に並べた RGBD Side-by-Side PNG データと推奨ファイル名を取得する
    public func currentRGBDSideBySidePNG() -> (pngData: Data, suggestedFileName: String)? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard let state = cachedDepthState else { return nil }

        // 1. カラー元画像 (RGB) の取得
        let colorCG: CGImage
        if let existing = state.colorImage {
            colorCG = existing
        } else if let url = state.imageURL, let loaded = try? Self.loadOrientedCGImage(from: url) {
            colorCG = loaded
        } else {
            return nil
        }

        // 2. 深度マップ (16-bit Grayscale CGImage) の生成
        guard let depthCG = Self.encodeDisparityTo16BitCGImage(
            values: state.nativeValues,
            width: state.nativeWidth,
            height: state.nativeHeight
        ) else {
            return nil
        }

        // 3. 左右並び (Side-by-Side: 左にRGB、右にDepth) のキャンバスに合成
        let targetW = colorCG.width
        let targetH = colorCG.height
        let totalW = targetW * 2

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let context = CGContext(
            data: nil,
            width: totalW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: totalW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            return nil
        }

        context.interpolationQuality = .high
        // 左半分: カラー元画像
        context.draw(colorCG, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        // 右半分: デプスマップ
        context.draw(depthCG, in: CGRect(x: targetW, y: 0, width: targetW, height: targetH))

        guard let combinedCG = context.makeImage() else { return nil }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, combinedCG, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }

        let baseName = (state.imageFileName as NSString).deletingPathExtension
        let outputName = "\(baseName)_rgbd.png"
        return (mutableData as Data, outputName)
    }

    private var loadedModelURL: URL?
    private var loadedFunctionName: String?
    private var vnModel: VNCoreMLModel?
    private var mlModel: MLModel?

    /// デフォルトのモデル保存ディレクトリ (~/Library/Application Support/DepthStereo/Models)
    public static var defaultModelsDirectory: URL {
        StudioModelLocator.preferredStorageDirectory(appFolder: "DepthStereo", subpath: "Models", createIfMissing: false)
    }

    /// 旧バージョンのレガシーモデル保存ディレクトリ (~/Library/Application Support/SplatStereo/Models)
    public static var legacyModelsDirectory: URL {
        StudioModelLocator.preferredStorageDirectory(appFolder: "SplatStereo", subpath: "Models", createIfMissing: false)
    }

    public static var defaultSmallModelURL: URL {
        if let found = modelURL(for: .depthAnythingV2Small) {
            return found
        }
        return defaultModelsDirectory.appendingPathComponent("DepthAnythingV2SmallF16.mlpackage", isDirectory: true)
    }

    /// 指定した深度エンジンのローカルモデルURLを探索する (.mlmodelc または .mlpackage)
    public static func modelURL(for engine: DepthEngine) -> URL? {
        let fm = FileManager.default
        var searchDirs = StudioModelLocator.existingModelRoots(preferredAppFolder: "DepthStereo", subpath: "Models").map(\.url)
        if engine == .depthPro {
            searchDirs += StudioModelLocator.existingModelRoots(
                preferredAppFolder: "DepthStereo",
                subpath: "",
                includeLegacyFallback: true
            ).map(\.url)
        }

        for dir in searchDirs {
            for name in engine.candidateFileNames {
                let candidate = dir.appendingPathComponent(name)
                if candidate.pathExtension.lowercased() == "mlmodelc" {
                    if fm.fileExists(atPath: candidate.path) {
                        return candidate
                    }
                } else {
                    let weightFile = candidate.appendingPathComponent("Data/com.apple.CoreML/weights/weight.bin")
                    let manifestFile = candidate.appendingPathComponent("Manifest.json")
                    if fm.fileExists(atPath: weightFile.path) || fm.fileExists(atPath: manifestFile.path) {
                        return candidate
                    }
                }
            }
        }

        if engine == .depthAnythingV2Small {
            let custom = AppSettings.shared.depthAnythingModelPath
            if !custom.isEmpty && fm.fileExists(atPath: custom) {
                return URL(fileURLWithPath: custom)
            }
        }
        return nil
    }

    /// 指定した深度エンジンのモデルがローカルにインストール済みかどうかを返す
    public static func isModelInstalled(for engine: DepthEngine) -> Bool {
        modelURL(for: engine) != nil
    }

    /// いずれかのCore ML深度モデルが1つ以上インストールされているか
    public static var isAnyCoreMLModelInstalled: Bool {
        DepthEngine.allCases.contains { isModelInstalled(for: $0) }
    }

    /// Apple Depth Pro モデルの探索 (DepthStereo Models, SplatStereo Models, または DepthMakerMac キャッシュ)
    public static var depthProModelURL: URL? {
        modelURL(for: .depthPro)
    }

    public static var isDepthProInstalled: Bool {
        isModelInstalled(for: .depthPro)
    }

    public static var isDefaultModelInstalled: Bool {
        isModelInstalled(for: .depthAnythingV2Small)
    }

    public func releaseModel() {
        vnModel = nil
        mlModel = nil
        loadedModelURL = nil
        loadedFunctionName = nil
        depthPro2State = nil
    }

    // MARK: - Core ML Model Loading

    private func ensureModelLoaded(for engine: DepthEngine, functionName: String? = nil) async throws -> MLModel? {
        guard let modelURL = Self.modelURL(for: engine) else { return nil }
        if let current = loadedModelURL,
           current == modelURL,
           loadedFunctionName == functionName,
           let existing = mlModel {
            return existing
        }

        let compiledURL: URL
        if modelURL.pathExtension.lowercased() == "mlmodelc" {
            compiledURL = modelURL
        } else {
            compiledURL = try await compileModelIfNeeded(at: modelURL)
        }

        let config = MLModelConfiguration()
        // MoGe-2 ViT-L Mixed および Depth Pro 2 の Stateful 処理は CPU+GPU/All で最適動作
        config.computeUnits = (engine == .moge2ViTL || engine.isDepthPro2Engine) ? .cpuAndGPU : .all
        if let fnName = functionName {
            if #available(macOS 15.0, *) {
                config.functionName = fnName
            }
        }

        let loaded: MLModel
        var resolvedFunctionName = functionName
        do {
            loaded = try MLModel(contentsOf: compiledURL, configuration: config)
        } catch {
            let fallbackConfig = MLModelConfiguration()
            fallbackConfig.computeUnits = engine.isDepthPro2Engine ? .cpuAndGPU : .all
            loaded = try MLModel(contentsOf: compiledURL, configuration: fallbackConfig)
            resolvedFunctionName = nil
        }

        self.mlModel = loaded
        self.vnModel = nil
        self.loadedModelURL = modelURL
        self.loadedFunctionName = resolvedFunctionName
        self.depthPro2State = nil
        return loaded
    }

    private func ensureDepthProModelLoaded() async throws -> MLModel? {
        try await ensureModelLoaded(for: .depthPro)
    }

    private func ensureCoreMLModelLoaded(for engine: DepthEngine = .depthAnythingV2Small) async throws -> VNCoreMLModel? {
        guard let modelURL = Self.modelURL(for: engine) else { return nil }
        if let current = loadedModelURL, current == modelURL, let existing = vnModel {
            return existing
        }

        guard let loadedMLModel = try await ensureModelLoaded(for: engine) else {
            return nil
        }
        let loadedVNModel = try VNCoreMLModel(for: loadedMLModel)
        self.vnModel = loadedVNModel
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

    /// 画像URLから RGB CGImage と 正規化 Disparity Map (0.0=手前 ~ 1.0=奥) を推論する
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

        let imageFileName = imageURL.lastPathComponent

        // 2.5 プロジェクトファイル (.dstereo) に保存済みのデプスマップがある場合はAI推論をスキップして高速復元
        let restoredItem = takePendingRestoredDepth(for: imageFileName)

        if let restored = restoredItem,
           let decoded = Self.decodeDisparityFrom16BitPNG(data: restored.pngData) {
            updateCachedDepthState(CachedDepthState(
                imageFileName: imageFileName,
                nativeValues: decoded.values,
                nativeWidth: decoded.width,
                nativeHeight: decoded.height,
                sourceType: restored.sourceType,
                encodedPNGData: restored.pngData,
                colorImage: cgImage,
                imageURL: imageURL
            ))

            let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            await MainActor.run {
                self.lastSourceType = restored.sourceType
                self.lastInferenceTimeMs = elapsedMs
                self.isRestoredFromProject = true
                self.statusMessage = String(format: "保存済みデプスマップ復元完了 (%.0f ms)", elapsedMs)
            }
            return DepthInferenceResult(
                colorImage: cgImage,
                disparityValues: decoded.values,
                depthWidth: decoded.width,
                depthHeight: decoded.height,
                sourceType: restored.sourceType,
                inferenceTimeMs: elapsedMs
            )
        }

        // 3. HEIC 内蔵ポートレート Disparity / Depth 補助データの抽出試行
        if preferEmbeddedHEIC,
           let embedded = Self.extractEmbeddedDisparity(from: imageURL) {
            updateCachedDepthState(CachedDepthState(
                imageFileName: imageFileName,
                nativeValues: embedded.values,
                nativeWidth: embedded.width,
                nativeHeight: embedded.height,
                sourceType: .embeddedHEIC,
                encodedPNGData: nil,
                colorImage: cgImage,
                imageURL: imageURL
            ))

            let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            await MainActor.run {
                self.lastSourceType = .embeddedHEIC
                self.lastInferenceTimeMs = elapsedMs
                self.isRestoredFromProject = false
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

        // 4. ユーザー選択のAI深度エンジンを最優先とし、未導入時はインストール済みの他エンジンへフォールバック
        let selectedEngine = DepthEngine(rawValue: AppSettings.shared.depthModelEngine) ?? .depthPro
        var candidateEngines: [DepthEngine] = [selectedEngine]
        let fallbackOrder: [DepthEngine] = [
            .depthPro2Huge,
            .depthPro2Large,
            .depthPro2Base,
            .depthPro2Small,
            .moge2ViTL,
            .moge2ViTB,
            .depthAnythingV3Mono,
            .depthPro,
            .depthAnythingV2Large,
            .depthAnythingV2Small
        ]
        for fb in fallbackOrder where !candidateEngines.contains(fb) {
            candidateEngines.append(fb)
        }

        if cachedDepthState?.imageFileName != imageFileName {
            depthPro2State = nil
        }

        for engine in candidateEngines where Self.isModelInstalled(for: engine) {
            await MainActor.run {
                self.statusMessage = "\(engine.displayName) で推論中..."
            }
            if let engineResult = try? await runSingleEngineInference(engine: engine, cgImage: cgImage) {
                updateCachedDepthState(CachedDepthState(
                    imageFileName: imageFileName,
                    nativeValues: engineResult.nativeValues,
                    nativeWidth: engineResult.nativeWidth,
                    nativeHeight: engineResult.nativeHeight,
                    sourceType: engine.sourceType,
                    encodedPNGData: nil,
                    colorImage: cgImage,
                    imageURL: imageURL
                ))

                let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                if AppSettings.shared.releaseAIModelsAfterGeneration {
                    releaseModel()
                }
                await MainActor.run {
                    self.lastSourceType = engine.sourceType
                    self.lastInferenceTimeMs = elapsedMs
                    self.isRestoredFromProject = false
                    self.statusMessage = String(format: "%@ 推論完了 (%.0f ms)", engine.shortLabel, elapsedMs)
                }
                return DepthInferenceResult(
                    colorImage: cgImage,
                    disparityValues: engineResult.values,
                    depthWidth: engineResult.width,
                    depthHeight: engineResult.height,
                    sourceType: engine.sourceType,
                    inferenceTimeMs: elapsedMs
                )
            }
        }

        // 5. Core ML モデル未導入時の即時フォールバック:
        //    macOS ネイティブ Vision (前景インスタンスマスク + 人物セグメンテーション + 注目度サリエンシー + 構造勾配)
        await MainActor.run {
            self.statusMessage = "Apple Vision Neural Depth で推論中..."
        }
        let visionResult = Self.runVisionNativeDepthEstimation(cgImage: cgImage)
        updateCachedDepthState(CachedDepthState(
            imageFileName: imageFileName,
            nativeValues: visionResult.values,
            nativeWidth: visionResult.width,
            nativeHeight: visionResult.height,
            sourceType: .visionNative,
            encodedPNGData: nil,
            colorImage: cgImage,
            imageURL: imageURL
        ))

        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        await MainActor.run {
            self.lastSourceType = .visionNative
            self.lastInferenceTimeMs = elapsedMs
            self.isRestoredFromProject = false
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

    /// 選択された単一エンジンの Core ML 推論を実行する
    private func runSingleEngineInference(
        engine: DepthEngine,
        cgImage: CGImage
    ) async throws -> (values: [Float], width: Int, height: Int, nativeValues: [Float], nativeWidth: Int, nativeHeight: Int)? {
        switch engine {
        case .depthPro2Small, .depthPro2Base, .depthPro2Large, .depthPro2Huge:
            let fnName: String? = AppSettings.shared.depthPro2HighRes720p ? "res_1280x720" : nil
            guard let model = try await ensureModelLoaded(for: engine, functionName: fnName) else { return nil }
            return try runDepthPro2Inference(model: model, cgImage: cgImage, reuseTemporalState: false)

        case .depthPro:
            guard let model = try await ensureDepthProModelLoaded() else { return nil }
            return try Self.runDepthProInference(model: model, cgImage: cgImage)

        case .moge2ViTB:
            guard let model = try await ensureModelLoaded(for: .moge2ViTB) else { return nil }
            let res = try Self.runMoGeInference(model: model, cgImage: cgImage)
            return (res.values, res.width, res.height, res.values, res.width, res.height)

        case .moge2ViTL:
            let isPortrait = cgImage.height > cgImage.width
            let fnName = isPortrait ? "portrait" : "landscape"
            guard let model = try await ensureModelLoaded(for: .moge2ViTL, functionName: fnName) else { return nil }
            let res = try Self.runMoGeInference(model: model, cgImage: cgImage)
            return (res.values, res.width, res.height, res.values, res.width, res.height)

        case .depthAnythingV3Mono:
            guard let model = try await ensureModelLoaded(for: .depthAnythingV3Mono) else { return nil }
            let res = try Self.runUniversalDepthInference(model: model, cgImage: cgImage, isDirectDepth: true)
            return (res.values, res.width, res.height, res.values, res.width, res.height)

        case .depthAnythingV2Large:
            if let model = try await ensureModelLoaded(for: .depthAnythingV2Large),
               let res = try? Self.runUniversalDepthInference(model: model, cgImage: cgImage, isDirectDepth: false) {
                return (res.values, res.width, res.height, res.values, res.width, res.height)
            }
            guard let vnModel = try await ensureCoreMLModelLoaded(for: .depthAnythingV2Large) else { return nil }
            let res = try Self.runCoreMLDepthInference(vnModel: vnModel, cgImage: cgImage)
            return (res.values, res.width, res.height, res.values, res.width, res.height)

        case .depthAnythingV2Small:
            guard let vnModel = try await ensureCoreMLModelLoaded(for: .depthAnythingV2Small) else { return nil }
            let res = try Self.runCoreMLDepthInference(vnModel: vnModel, cgImage: cgImage)
            return (res.values, res.width, res.height, res.values, res.width, res.height)
        }
    }

    /// Apple Depth Pro 2 (時間的一貫性+高精細メトリック視差) による推論
    private func runDepthPro2Inference(
        model: MLModel,
        cgImage: CGImage,
        reuseTemporalState: Bool = false
    ) throws -> (values: [Float], width: Int, height: Int, nativeValues: [Float], nativeWidth: Int, nativeHeight: Int) {
        let inputDescs = model.modelDescription.inputDescriptionsByName
        let frameDesc = inputDescs["frame"]?.multiArrayConstraint
        let shape = frameDesc?.shape.map { $0.intValue } ?? []
        let targetH = shape.count >= 4 && shape[2] > 0 ? shape[2] : 480
        let targetW = shape.count >= 4 && shape[3] > 0 ? shape[3] : 854
        let dataType = frameDesc?.dataType ?? .float16

        // 1. [1, 3, H, W] の Float16 MultiArray (RGB in [0, 1]) を構築
        let frameArray = try Self.createRGBMultiArray(
            from: cgImage,
            width: targetW,
            height: targetH,
            shape: [1, 3, NSNumber(value: targetH), NSNumber(value: targetW)],
            dataType: dataType,
            isNHWC: false
        )

        let inputProvider = try MLDictionaryFeatureProvider(dictionary: [
            "frame": MLFeatureValue(multiArray: frameArray)
        ])

        // 2. Stateful 推論 (macOS 15+) — 静止画単発推論では都度新規 MLState を生成し残像・モデル切替不整合を防止
        let prediction: MLFeatureProvider
        if #available(macOS 15.0, *) {
            let state: MLState
            if reuseTemporalState, let existing = depthPro2State as? MLState {
                state = existing
            } else {
                let newState = model.makeState()
                if reuseTemporalState {
                    depthPro2State = newState
                }
                state = newState
            }
            prediction = try model.prediction(from: inputProvider, using: state)
        } else {
            prediction = try model.prediction(from: inputProvider)
        }

        // 3. inverse_depth 出力テンソル (手前が大きいメトリック視差) の抽出
        let outNames = prediction.featureNames
        var depthData: (values: [Float], width: Int, height: Int)?

        if outNames.contains("inverse_depth"),
           let fVal = prediction.featureValue(for: "inverse_depth") {
            if let ma = fVal.multiArrayValue {
                depthData = Self.extractChannelFloats(from: ma, channelIndex: 0)
            } else if let pb = fVal.imageBufferValue {
                depthData = Self.extractFloats(from: pb)
            }
        }

        if depthData == nil {
            for name in outNames {
                if let ma = prediction.featureValue(for: name)?.multiArrayValue, ma.shape.count >= 2 {
                    depthData = Self.extractChannelFloats(from: ma, channelIndex: 0)
                    break
                }
            }
        }

        guard var extracted = depthData, extracted.width > 0 && extracted.height > 0 else {
            throw NSError(domain: "DepthAnythingRunner", code: -41, userInfo: [NSLocalizedDescriptionKey: "Depth Pro 2 出力から inverse_depth を取得できませんでした"])
        }

        // 4. ロバストパーセンタイル正規化 (手前=0.0/黒 ~ 奥=1.0/白)
        Self.normalizeDepthPro2Disparity(&extracted.values, width: extracted.width, height: extracted.height)

        return (extracted.values, extracted.width, extracted.height, extracted.values, extracted.width, extracted.height)
    }

    /// Apple Depth Pro 2 専用:
    /// `inverse_depth` (手前が大きい視差量) に対し、2%〜98% パーセンタイルで外れ値を除去し、
    /// DepthStereo 統一仕様 (手前=0.0/黒 ~ 奥=1.0/白) に反転正規化する。
    public static func normalizeDepthPro2Disparity(_ values: inout [Float], width: Int, height: Int) {
        guard !values.isEmpty else { return }

        let step = max(1, values.count / 65536)
        var samples = [Float]()
        samples.reserveCapacity(values.count / step + 1)
        var idx = 0
        while idx < values.count {
            let v = values[idx]
            if v.isFinite && v > 0 {
                samples.append(v)
            }
            idx += step
        }
        guard !samples.isEmpty else { return }
        samples.sort()

        let lowIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.02)))
        let highIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.98)))
        let pLow = samples[lowIdx]
        let pHigh = samples[highIdx]
        let span: Float = (pHigh - pLow) > 1e-6 ? (pHigh - pLow) : 1.0

        for i in 0..<values.count {
            let v = values[i]
            let clamped = min(max(v.isFinite ? v : pLow, pLow), pHigh)
            let norm = (clamped - pLow) / span // 0.0=奥, 1.0=手前
            values[i] = 1.0 - norm              // 0.0=手前(黒), 1.0=奥(白)
        }
    }

    // MARK: - External Grayscale Depth Map Loader

    /// 外部デプスマップ画像 (PNG/TIFF/JPEG等) を既存の RGB 画像に適用する
    public func loadExternalDepthMap(from depthURL: URL, for colorImage: CGImage) throws -> DepthInferenceResult {
        let t0 = CFAbsoluteTimeGetCurrent()
        let depthCG = try Self.loadOrientedCGImage(from: depthURL)
        let w = depthCG.width
        let h = depthCG.height
        var rawFloats: [Float]
        if let direct = RGBDImageCodec.extractNormalizedDisparity(from: depthCG) {
            rawFloats = direct
        } else {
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
            rawFloats = grayBytes.map { Float($0) / 255.0 }
        }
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
    ) throws -> (values: [Float], width: Int, height: Int, nativeValues: [Float], nativeWidth: Int, nativeHeight: Int) {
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

        // 7. Metal ハードウェア・バイリニアサンプラーが正規化UV (0.0~1.0) で直接補間するため、
        // CPUでの4Kアップスケールを廃止しネイティブ 1536x1536 のまま高速転送
        return (depthValues, targetW, targetH, depthValues, targetW, targetH)
    }

    // MARK: - 16-bit Lossless Grayscale PNG Serialization for Project Saving

    /// 正規化済み Disparity Float 配列 (0.0~1.0) から 16-bit グレースケール CGImage を生成する
    public static func encodeDisparityTo16BitCGImage(values: [Float], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, values.count == width * height else { return nil }
        let count = width * height
        var scaled = [Float](repeating: 0, count: count)
        var minVal: Float = 0.0
        var maxVal: Float = 1.0
        var scale: Float = 65535.0
        vDSP_vclip(values, 1, &minVal, &maxVal, &scaled, 1, vDSP_Length(count))
        vDSP_vsmul(scaled, 1, &scale, &scaled, 1, vDSP_Length(count))

        var u16 = [UInt16](repeating: 0, count: count)
        vDSP_vfixru16(scaled, 1, &u16, 1, vDSP_Length(count))

        let rawData = u16.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: rawData as CFData) else { return nil }
        let cs = CGColorSpaceCreateDeviceGray()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 16,
            bitsPerPixel: 16,
            bytesPerRow: width * 2,
            space: cs,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    /// 正規化済み Disparity Float 配列 (0.0~1.0) を 16-bit グレースケール PNG データへロスレス圧縮エンコードする
    public static func encodeDisparityTo16BitPNG(values: [Float], width: Int, height: Int) -> Data? {
        guard let cgImg = encodeDisparityTo16BitCGImage(values: values, width: width, height: height) else { return nil }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImg, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }

    /// 16-bit グレースケール PNG データから正規化済み Disparity Float 配列 (0.0~1.0) を高速復元する
    public static func decodeDisparityFrom16BitPNG(data: Data) -> (values: [Float], width: Int, height: Int)? {
        guard let imgSrc = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImg = CGImageSourceCreateImageAtIndex(imgSrc, 0, nil),
              let outFloats = RGBDImageCodec.extractNormalizedDisparity(from: cgImg) else {
            return nil
        }
        return (outFloats, cgImg.width, cgImg.height)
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

    // MARK: - MoGe-2 (ViT-B / ViT-L Normal) & Depth Anything 3 (DA3) Universal Core ML Inference

    /// MoGe-2 (ViT-B / ViT-L Normal) 推論:
    /// メトリック深度 (`depth` または `points` の Z チャネル)、有効領域/空マスク (`mask`)、および表面法線 (`normal`) を統合し、
    /// 空・無限遠の破綻防止と被写体表面の立体的な丸み（書き割り感の解消）を実現する。
    private static func runMoGeInference(
        model: MLModel,
        cgImage: CGImage
    ) throws -> (values: [Float], width: Int, height: Int) {
        let inputProvider = try prepareUniversalInputProvider(for: model, cgImage: cgImage, defaultSize: 504)
        let prediction = try model.prediction(from: inputProvider)

        let outNames = prediction.featureNames
        var depthData: (values: [Float], width: Int, height: Int)?

        // 1. `depth` テンソル (1ch) または `points` テンソル (3ch の Z=channel 2) から実測深度を抽出
        if outNames.contains("depth"),
           let fVal = prediction.featureValue(for: "depth") {
            if let ma = fVal.multiArrayValue {
                depthData = extractChannelFloats(from: ma, channelIndex: 0)
            } else if let pb = fVal.imageBufferValue {
                depthData = extractFloats(from: pb)
            }
        }
        if depthData == nil,
           outNames.contains("points"),
           let pointsMA = prediction.featureValue(for: "points")?.multiArrayValue {
            depthData = extractChannelFloats(from: pointsMA, channelIndex: 2)
        }
        if depthData == nil {
            // フォールバック: 最初に見つかった2D/3D出力テンソルを使用
            for name in outNames {
                if let ma = prediction.featureValue(for: name)?.multiArrayValue, ma.shape.count >= 2 {
                    depthData = extractChannelFloats(from: ma, channelIndex: 0)
                    break
                }
            }
        }

        guard var extractedDepth = depthData else {
            throw NSError(domain: "DepthAnythingRunner", code: -30, userInfo: [NSLocalizedDescriptionKey: "MoGe-2出力からdepth/pointsを取得できませんでした"])
        }

        let w = extractedDepth.width
        let h = extractedDepth.height

        // 2. `mask` (有効領域マスク: < 0.5 は空・無限遠領域) の抽出
        var maskValues: [Float]? = nil
        if outNames.contains("mask"),
           let maskMA = prediction.featureValue(for: "mask")?.multiArrayValue {
            let extractedMask = extractChannelFloats(from: maskMA, channelIndex: 0)
            if extractedMask.width == w && extractedMask.height == h {
                maskValues = extractedMask.values
            } else if extractedMask.width > 0 && extractedMask.height > 0 {
                maskValues = resizeFloatMap(extractedMask.values, srcW: extractedMask.width, srcH: extractedMask.height, dstW: w, dstH: h)
            }
        }

        // 3. `normal` (カメラ座標系の表面法線: channel 2 = Nz) の抽出
        var normalZValues: [Float]? = nil
        if outNames.contains("normal"),
           let normalMA = prediction.featureValue(for: "normal")?.multiArrayValue {
            let extractedNormalZ = extractChannelFloats(from: normalMA, channelIndex: 2)
            if extractedNormalZ.width == w && extractedNormalZ.height == h {
                normalZValues = extractedNormalZ.values
            } else if extractedNormalZ.width > 0 && extractedNormalZ.height > 0 {
                normalZValues = resizeFloatMap(extractedNormalZ.values, srcW: extractedNormalZ.width, srcH: extractedNormalZ.height, dstW: w, dstH: h)
            }
        }

        // 4. メトリック深度 + 空マスク固定 + 表面法線レリーフ統合正規化 (0.0=手前/黒 ~ 1.0=奥/白)
        normalizeMoGeDepthRobust(
            &extractedDepth.values,
            maskValues: maskValues,
            normalZValues: normalZValues,
            width: w,
            height: h
        )
        return extractedDepth
    }

    /// Depth Anything 3 (DA3Mono-Large) および Depth Anything V2 Large 用の汎用 Core ML 推論
    private static func runUniversalDepthInference(
        model: MLModel,
        cgImage: CGImage,
        isDirectDepth: Bool
    ) throws -> (values: [Float], width: Int, height: Int) {
        let inputProvider = try prepareUniversalInputProvider(for: model, cgImage: cgImage, defaultSize: 504)
        let prediction = try model.prediction(from: inputProvider)

        var extracted: (values: [Float], width: Int, height: Int)?
        let preferredNames = ["depth", "depthOutput", "disparity", "predicted_depth", "output"]
        for name in preferredNames where prediction.featureNames.contains(name) {
            if let fVal = prediction.featureValue(for: name) {
                if let pb = fVal.imageBufferValue {
                    extracted = extractFloats(from: pb)
                    break
                } else if let ma = fVal.multiArrayValue {
                    extracted = extractChannelFloats(from: ma, channelIndex: 0)
                    break
                }
            }
        }

        if extracted == nil {
            for name in prediction.featureNames {
                if let fVal = prediction.featureValue(for: name) {
                    if let pb = fVal.imageBufferValue {
                        extracted = extractFloats(from: pb)
                        break
                    } else if let ma = fVal.multiArrayValue, ma.shape.count >= 2 {
                        extracted = extractChannelFloats(from: ma, channelIndex: 0)
                        break
                    }
                }
            }
        }

        guard var result = extracted else {
            throw NSError(domain: "DepthAnythingRunner", code: -31, userInfo: [NSLocalizedDescriptionKey: "Core ML モデルから深度出力を取得できませんでした"])
        }

        if isDirectDepth {
            // DA3Mono-Large 等の指数深度出力 (depth = exp(x) > 0: 小さい=手前, 大きい=奥) を対数・逆深度ハイブリッドで階調豊かに正規化
            normalizeDA3DepthRobust(&result.values, width: result.width, height: result.height)
            // DA3Mono-LARGE (Merlef版等) が `sky` セグメンテーション出力 (> 0.5 が空領域) を持つ場合は空を 1.0 (無限遠) にピン留め
            if prediction.featureNames.contains("sky"),
               let skyMA = prediction.featureValue(for: "sky")?.multiArrayValue {
                let skyData = extractChannelFloats(from: skyMA, channelIndex: 0)
                let skyMap: [Float]
                if skyData.width == result.width && skyData.height == result.height {
                    skyMap = skyData.values
                } else if skyData.width > 0 && skyData.height > 0 {
                    skyMap = resizeFloatMap(skyData.values, srcW: skyData.width, srcH: skyData.height, dstW: result.width, dstH: result.height)
                } else {
                    skyMap = []
                }
                if skyMap.count == result.values.count {
                    for i in 0..<result.values.count where skyMap[i] > 0.5 {
                        result.values[i] = 1.0
                    }
                }
            }
        } else {
            // DAv2 等の相対視差 (大きい=手前, 小さい=奥) を正規化
            normalizeDepthFromDisparity(&result.values, width: result.width, height: result.height)
        }
        return result
    }

    /// 任意の Core ML モデルの入力仕様 (`ImageType` または `MultiArray [1, 3, H, W]`) を自動判別して FeatureProvider を構築する
    private static func prepareUniversalInputProvider(
        for model: MLModel,
        cgImage: CGImage,
        defaultSize: Int = 504
    ) throws -> MLDictionaryFeatureProvider {
        let inputDescs = model.modelDescription.inputDescriptionsByName
        let preferredInputNames = ["image", "colorImage", "input", "pixel_values", "x"]
        var primaryName: String? = preferredInputNames.first { inputDescs[$0] != nil }
        if primaryName == nil {
            primaryName = inputDescs.first(where: { $0.value.type == .image || $0.value.type == .multiArray })?.key
        }
        guard let inputName = primaryName, let desc = inputDescs[inputName] else {
            throw NSError(domain: "DepthAnythingRunner", code: -32, userInfo: [NSLocalizedDescriptionKey: "Core ML モデルの入力定義が見つかりません"])
        }

        var dict = [String: Any]()

        if desc.type == .image {
            let targetW = max(64, desc.imageConstraint?.pixelsWide ?? defaultSize)
            let targetH = max(64, desc.imageConstraint?.pixelsHigh ?? defaultSize)
            let pixelBuffer = try createResizedPixelBuffer(from: cgImage, width: targetW, height: targetH)
            dict[inputName] = MLFeatureValue(pixelBuffer: pixelBuffer)
        } else if desc.type == .multiArray, let constraint = desc.multiArrayConstraint {
            let shape = constraint.shape.map { $0.intValue }
            // [1, 3, H, W] または [3, H, W] または [1, H, W, 3] を判別
            let targetW: Int
            let targetH: Int
            let isNHWC: Bool
            if shape.count == 4 {
                if shape[3] == 3 && shape[1] > 3 {
                    isNHWC = true
                    targetH = shape[1] > 0 ? shape[1] : defaultSize
                    targetW = shape[2] > 0 ? shape[2] : defaultSize
                } else {
                    isNHWC = false
                    targetH = shape[2] > 0 ? shape[2] : defaultSize
                    targetW = shape[3] > 0 ? shape[3] : defaultSize
                }
            } else if shape.count == 3 {
                isNHWC = (shape[2] == 3 && shape[0] > 3)
                targetH = isNHWC ? shape[0] : shape[1]
                targetW = isNHWC ? shape[1] : shape[2]
            } else {
                isNHWC = false
                targetW = defaultSize
                targetH = defaultSize
            }

            let multiArray = try createRGBMultiArray(
                from: cgImage,
                width: targetW,
                height: targetH,
                shape: constraint.shape,
                dataType: constraint.dataType,
                isNHWC: isNHWC
            )
            dict[inputName] = MLFeatureValue(multiArray: multiArray)
        } else {
            throw NSError(domain: "DepthAnythingRunner", code: -33, userInfo: [NSLocalizedDescriptionKey: "未対応のCore ML入力型です"])
        }

        return try MLDictionaryFeatureProvider(dictionary: dict)
    }

    private static func createResizedPixelBuffer(from cgImage: CGImage, width: Int, height: Int) throws -> CVPixelBuffer {
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var pixelBufferOpt: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &pixelBufferOpt
        )
        guard status == kCVReturnSuccess, let pixelBuffer = pixelBufferOpt else {
            throw NSError(domain: "DepthAnythingRunner", code: -34, userInfo: [NSLocalizedDescriptionKey: "CVPixelBufferの確保に失敗しました"])
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw NSError(domain: "DepthAnythingRunner", code: -34, userInfo: [NSLocalizedDescriptionKey: "CVPixelBufferのベースアドレス取得に失敗しました"])
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let cs = CGColorSpaceCreateDeviceRGB()
        let bInfo = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let ctx = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: bInfo
        ) else {
            throw NSError(domain: "DepthAnythingRunner", code: -34, userInfo: [NSLocalizedDescriptionKey: "CGContextの生成に失敗しました"])
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixelBuffer
    }

    private static func createRGBMultiArray(
        from cgImage: CGImage,
        width: Int,
        height: Int,
        shape: [NSNumber],
        dataType: MLMultiArrayDataType,
        isNHWC: Bool
    ) throws -> MLMultiArray {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let bInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: bInfo
        ) else {
            throw NSError(domain: "DepthAnythingRunner", code: -35, userInfo: [NSLocalizedDescriptionKey: "MultiArray用CGContextの生成に失敗しました"])
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let resolvedShape: [NSNumber] = shape.isEmpty
            ? [1, 3, NSNumber(value: height), NSNumber(value: width)]
            : shape
        let multiArray = try MLMultiArray(shape: resolvedShape, dataType: dataType)
        let strides = multiArray.strides.map { $0.intValue }
        let inv255: Float = 1.0 / 255.0

        // NCHW [1, 3, H, W] または NHWC [1, H, W, 3] のストライド解決
        let cStride: Int
        let yStride: Int
        let xStride: Int
        if strides.count == 4 {
            if isNHWC {
                yStride = strides[1]
                xStride = strides[2]
                cStride = strides[3]
            } else {
                cStride = strides[1]
                yStride = strides[2]
                xStride = strides[3]
            }
        } else if strides.count == 3 {
            if isNHWC {
                yStride = strides[0]
                xStride = strides[1]
                cStride = strides[2]
            } else {
                cStride = strides[0]
                yStride = strides[1]
                xStride = strides[2]
            }
        } else {
            cStride = width * height
            yStride = width
            xStride = 1
        }

        if dataType == .float16 {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: Float16.self)
            for y in 0..<height {
                let rowRGBA = y * width * 4
                let rowOut = y * yStride
                for x in 0..<width {
                    let px = rowRGBA + x * 4
                    let baseOut = rowOut + x * xStride
                    ptr[baseOut] = Float16(Float(rgba[px]) * inv255)
                    ptr[baseOut + cStride] = Float16(Float(rgba[px + 1]) * inv255)
                    ptr[baseOut + 2 * cStride] = Float16(Float(rgba[px + 2]) * inv255)
                }
            }
        } else {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: Float.self)
            for y in 0..<height {
                let rowRGBA = y * width * 4
                let rowOut = y * yStride
                for x in 0..<width {
                    let px = rowRGBA + x * 4
                    let baseOut = rowOut + x * xStride
                    ptr[baseOut] = Float(rgba[px]) * inv255
                    ptr[baseOut + cStride] = Float(rgba[px + 1]) * inv255
                    ptr[baseOut + 2 * cStride] = Float(rgba[px + 2]) * inv255
                }
            }
        }
        return multiArray
    }

    /// 多次元 MLMultiArray (`[1, C, H, W]`, `[1, H, W, C]`, `[1, H, W]`, `[H, W]`) から指定チャネルの2Dマップを高速抽出する
    private static func extractChannelFloats(
        from multiArray: MLMultiArray,
        channelIndex: Int = 0
    ) -> (values: [Float], width: Int, height: Int) {
        let shape = multiArray.shape.map { $0.intValue }
        let strides = multiArray.strides.map { $0.intValue }

        // 1チャンネルまたは最後の2次元が (H, W) の標準ケースで channelIndex == 0 の場合は高速パスを使用
        if channelIndex == 0 {
            if shape.count == 2 || (shape.count == 3 && shape[0] == 1) || (shape.count == 4 && shape[0] == 1 && shape[1] == 1) {
                return extractFloats(from: multiArray)
            }
        }

        let height: Int
        let width: Int
        let cStride: Int
        let yStride: Int
        let xStride: Int
        let channels: Int

        if shape.count == 4 {
            // [1, C, H, W] vs [1, H, W, C]
            if shape[3] <= 4 && shape[1] > 4 {
                channels = shape[3]
                height = shape[1]
                width = shape[2]
                yStride = strides[1]
                xStride = strides[2]
                cStride = strides[3]
            } else {
                channels = shape[1]
                height = shape[2]
                width = shape[3]
                cStride = strides[1]
                yStride = strides[2]
                xStride = strides[3]
            }
        } else if shape.count == 3 {
            // [C, H, W] vs [H, W, C]
            if shape[2] <= 4 && shape[0] > 4 {
                channels = shape[2]
                height = shape[0]
                width = shape[1]
                yStride = strides[0]
                xStride = strides[1]
                cStride = strides[2]
            } else {
                channels = shape[0]
                height = shape[1]
                width = shape[2]
                cStride = strides[0]
                yStride = strides[1]
                xStride = strides[2]
            }
        } else {
            return extractFloats(from: multiArray)
        }

        let targetC = max(0, min(channels - 1, channelIndex))
        let cOffset = targetC * cStride
        var out = [Float](repeating: 0, count: width * height)

        if multiArray.dataType == .float16 {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: Float16.self)
            for y in 0..<height {
                let rowBase = cOffset + y * yStride
                let dstRow = y * width
                for x in 0..<width {
                    out[dstRow + x] = Float(ptr[rowBase + x * xStride])
                }
            }
        } else if multiArray.dataType == .float32 {
            let ptr = multiArray.dataPointer.assumingMemoryBound(to: Float.self)
            for y in 0..<height {
                let rowBase = cOffset + y * yStride
                let dstRow = y * width
                for x in 0..<width {
                    out[dstRow + x] = ptr[rowBase + x * xStride]
                }
            }
        } else {
            for y in 0..<height {
                let rowBase = cOffset + y * yStride
                let dstRow = y * width
                for x in 0..<width {
                    let idx = rowBase + x * xStride
                    if idx < multiArray.count {
                        out[dstRow + x] = multiArray[idx].floatValue
                    }
                }
            }
        }

        return (out, width, height)
    }

    /// MoGe-2 専用: メトリック深度 + 空/無限遠マスク (`mask < 0.5`) + 表面法線 (`normalZ`) の統合正規化
    /// - 無効/空ピクセルをパーセンタイル計算から除外して最奥 (`1.0`) へピン留めし、背景の暴れを防止
    /// - 表面法線 Nz の局所曲率を微細ブレンドして被写体の「書き割り感 (Cardboard Effect)」を解消
    public static func normalizeMoGeDepthRobust(
        _ values: inout [Float],
        maskValues: [Float]?,
        normalZValues: [Float]?,
        width: Int,
        height: Int
    ) {
        let count = values.count
        guard count > 0 else { return }

        var isValid = [Bool](repeating: true, count: count)
        var validDisparities = [Float]()
        validDisparities.reserveCapacity(min(count, 65536))
        let sampleStep = max(1, count / 65536)

        for i in 0..<count {
            let m = values[i]
            let maskOk = (maskValues == nil) || (maskValues![i] >= 0.5)
            if maskOk && m.isFinite && m > 0.005 && m < 10000.0 {
                let disp = 1.0 / m
                values[i] = disp
                if i % sampleStep == 0 {
                    validDisparities.append(disp)
                }
            } else {
                isValid[i] = false
                values[i] = 0.0
            }
        }

        guard !validDisparities.isEmpty else {
            normalizeDepthRobust(&values, width: width, height: height)
            return
        }

        validDisparities.sort()
        let lowIdx = max(0, min(validDisparities.count - 1, Int(Float(validDisparities.count) * 0.02)))
        let highIdx = max(0, min(validDisparities.count - 1, Int(Float(validDisparities.count) * 0.98)))
        let pLow = validDisparities[lowIdx]
        let pHigh = validDisparities[highIdx]
        let span: Float = (pHigh - pLow) > 1e-6 ? (pHigh - pLow) : 1.0

        for i in 0..<count {
            if isValid[i] {
                let clamped = min(max(values[i], pLow), pHigh)
                // 1.0=手前, 0.0=奥 の正規化視差から、DepthStereo標準 (0.0=手前/黒, 1.0=奥/白) へ変換
                var d = 1.0 - (clamped - pLow) / span
                // 表面法線 Nz (カメラ正面を向く面ほど |Nz| ≈ 1.0, 輪郭へ傾く面ほど |Nz| → 0.0) による微細立体丸み付与
                if let nzArr = normalZValues {
                    let nz = abs(nzArr[i])
                    if nz.isFinite && nz <= 1.05 {
                        let relief = (nz - 0.5) * 0.022 * (1.0 - d)
                        d = min(1.0, max(0.0, d - relief))
                    }
                }
                values[i] = d
            } else {
                // 空・無限遠マスク領域は最奥 (1.0) に厳密固定
                values[i] = 1.0
            }
        }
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
        } else if format == kCVPixelFormatType_OneComponent16 {
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt16.self)
                for x in 0..<width {
                    out[y * width + x] = Float(rowPtr[x]) / 65535.0
                }
            }
        } else if format == kCVPixelFormatType_32BGRA || format == kCVPixelFormatType_32RGBA {
            // DepthAnything_v2_large 等の 3ch ImageType (BGRA/RGBA 8-bit) 出力に対応
            let inv255: Float = 1.0 / 255.0
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt8.self)
                let dstRow = y * width
                for x in 0..<width {
                    let px = x * 4
                    let c0 = Float(rowPtr[px])
                    let c1 = Float(rowPtr[px + 1])
                    let c2 = Float(rowPtr[px + 2])
                    out[dstRow + x] = ((c0 + c1 + c2) / 3.0) * inv255
                }
            }
        } else if format == kCVPixelFormatType_32ARGB || format == kCVPixelFormatType_32ABGR {
            let inv255: Float = 1.0 / 255.0
            for y in 0..<height {
                let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt8.self)
                let dstRow = y * width
                for x in 0..<width {
                    let px = x * 4
                    let c1 = Float(rowPtr[px + 1])
                    let c2 = Float(rowPtr[px + 2])
                    let c3 = Float(rowPtr[px + 3])
                    out[dstRow + x] = ((c1 + c2 + c3) / 3.0) * inv255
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

    /// Depth Anything 3 (DA3Mono-Large) 専用:
    /// モデル末尾の `exp(x)` によって指数膨張した相対深度 (小さい=手前, 大きい=奥) に対し、
    /// `log` スケールで線形ロジット空間へ戻した上で 1%〜98% パーセンタイル正規化を行い、
    /// 最近接の腕だけでなく中景の人物顔〜背景まで豊かな立体階調 (0.0=手前/黒 ~ 1.0=奥/白) を保持する。
    public static func normalizeDA3DepthRobust(_ values: inout [Float], width: Int, height: Int) {
        guard !values.isEmpty else { return }

        let step = max(1, values.count / 65536)
        var samples = [Float]()
        samples.reserveCapacity(values.count / step + 1)

        for i in 0..<values.count {
            let z = values[i]
            let logDepth: Float = (z.isFinite && z > 1e-4) ? logf(z) : 10.0
            values[i] = logDepth
            if i % step == 0 {
                samples.append(logDepth)
            }
        }

        samples.sort()
        let lowIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.01)))
        let highIdx = max(0, min(samples.count - 1, Int(Float(samples.count) * 0.98)))
        let pLow = samples[lowIdx]
        let pHigh = samples[highIdx]
        let span: Float = (pHigh - pLow) > 1e-6 ? (pHigh - pLow) : 1.0

        for i in 0..<values.count {
            let clamped = min(max(values[i], pLow), pHigh)
            // logDepth は小さい=手前, 大きい=奥 なので、そのまま [0.0=手前/黒, 1.0=奥/白] に一致
            values[i] = (clamped - pLow) / span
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
