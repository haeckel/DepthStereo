import Foundation
import SwiftUI
import Combine

/// 3DGS 生成エンジン (InfiniSplat) のレガシースタブ
@available(*, deprecated, message: "3DGS generation feature has been removed. Use DepthStereo directly.")
public final class InfiniSplatRunner: ObservableObject {
    public static let shared = InfiniSplatRunner()

    @Published public var isProcessing: Bool = false
    @Published public var progressMessage: String = ""
    @Published public var isDownloadingModel: Bool = false
    @Published public var downloadProgress: Double = 0.0
    @Published public var downloadStatusMessage: String = ""

    public var isEnvironmentReady: Bool { false }
    public var checkpointURL: URL? { nil }
    public var checkpointFileSizeString: String? { nil }

    private init() {}

    public func cancel() {}
    public func selectCustomDirectory() {}
    public func revealInFinder() {}
    public func downloadCheckpoint() async throws {}
}
