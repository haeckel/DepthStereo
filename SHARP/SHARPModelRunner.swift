import Foundation
import CoreML
import CoreImage
import AppKit

/// AIモデルのメモリ管理および共通エラー定義
public final class SHARPModelRunner: ObservableObject {
    public static let shared = SHARPModelRunner()

    @Published public var isProcessing: Bool = false
    @Published public var progressMessage: String = ""
    @Published public var isModelLoaded: Bool = false

    /// 各種AIモデル（Depth Anything / Outpaint / DDColor / Embedding）を解放する
    @MainActor
    public func releaseAllModels() {
        autoreleasepool {
            DepthAnythingRunner.shared.releaseModel()
            OutpaintRunner.shared.releaseModels()
            DDColorRunner.shared.releaseModel()
            EmbeddingGemmaService.shared.releaseModel()
        }
        print("[AIModelManager] All AI models released from memory successfully.")
    }

    /// 設定「処理後にAIモデルを解放」が有効な場合のみ全モデルを解放する
    @MainActor
    public func releaseModelsIfConfigured() {
        let shouldRelease = AppSettings.shared.releaseAIModelsAfterGeneration
        guard shouldRelease else {
            print("[AIModelManager] Retaining AI models in memory (speed-priority mode).")
            return
        }
        releaseAllModels()
    }

    // MARK: - Error Types

    public enum SHARPError: Error, LocalizedError {
        case imageLoadFailed
        case imageResizeFailed
        case contextCreationFailed
        case outputExtractionFailed

        public var errorDescription: String? {
            switch self {
            case .imageLoadFailed:
                return "Failed to load input image."
            case .imageResizeFailed:
                return "Failed to resize input image."
            case .contextCreationFailed:
                return "Failed to create graphics context."
            case .outputExtractionFailed:
                return "Failed to extract AI model output."
            }
        }
    }
}

public typealias AIModelManager = SHARPModelRunner
