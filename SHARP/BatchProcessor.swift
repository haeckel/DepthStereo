import Foundation
import SwiftUI
import Combine

/// 3DGS 一括生成プロセッサのレガシースタブ
@available(*, deprecated, message: "3DGS batch generation has been removed.")
public final class BatchProcessor: ObservableObject {
    public enum State {
        case idle
        case checkingConflicts
        case processing
        case completed
        case cancelled
    }

    public enum CollisionOption {
        case overwrite
        case skip
        case cancel
    }

    @Published public var state: State = .idle
    @Published public var progress: Double = 0.0
    @Published public var currentFileIndex: Int = 0
    @Published public var totalFiles: Int = 0
    @Published public var statusMessage: String = ""
    @Published public var inputURLs: [URL] = []
    @Published public var outputDirectory: URL?

    public init() {}
    public func scanFiles() async {}
    public func checkConflicts() -> Bool { false }
    public func startProcessing(runner: SHARPModelRunner, collisionOption: CollisionOption) {}
    public func stop() {}
}
