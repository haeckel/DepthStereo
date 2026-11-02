import Foundation
import SwiftUI
import Combine

/// 一括変換のロジックを管理するクラス
class BatchProcessor: ObservableObject {
    enum State {
        case idle
        case checkingConflicts
        case processing
        case completed
        case cancelled
    }
    
    enum CollisionOption {
        case overwrite
        case skip
        case cancel
    }
    
    @Published var state: State = .idle
    @Published var progress: Double = 0.0
    @Published var currentFileIndex: Int = 0
    @Published var totalFiles: Int = 0
    @Published var statusMessage: String = ""
    
    @Published var inputURLs: [URL] = []
    @Published var outputDirectory: URL?
    
    private var allImages: [URL] = []
    private var processingTask: Task<Void, Never>?
    
    /// 入力URL（ファイル・フォルダ混在）から画像ファイルをスキャンする
    func scanFiles() async {
        await MainActor.run { 
            state = .idle
            statusMessage = String(localized: "batch_status_scanning")
        }
        
        let fm = FileManager.default
        var images: [URL] = []
        let extensions = ["jpg", "jpeg", "png", "heic"]
        
        for url in inputURLs {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    // フォルダ直下の画像を検索（再帰なし）
                    if let contents = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) {
                        let folderImages = contents.filter { extensions.contains($0.pathExtension.lowercased()) }
                        images.append(contentsOf: folderImages)
                    }
                } else {
                    // ファイル自体をチェック
                    if extensions.contains(url.pathExtension.lowercased()) {
                        images.append(url)
                    }
                }
            }
        }
        
        // 重複を除去
        let uniqueImages = Array(Set(images))
        
        await MainActor.run {
            self.allImages = uniqueImages.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            self.totalFiles = allImages.count
            self.statusMessage = ""
        }
    }
    
    /// 出力フォルダの競合をチェックする
    func checkConflicts() -> Bool {
        guard let outDir = outputDirectory else { return false }
        let fm = FileManager.default
        for img in allImages {
            let plyName = img.deletingPathExtension().appendingPathExtension("ply").lastPathComponent
            let dest = outDir.appendingPathComponent(plyName)
            if fm.fileExists(atPath: dest.path) {
                return true // 一つでも存在すれば競合あり
            }
        }
        return false
    }
    
    /// 一括変換を開始する
    func startProcessing(runner: SHARPModelRunner, collisionOption: CollisionOption) {
        guard state != .processing, let outDir = outputDirectory else { return }
        
        processingTask = Task {
            await MainActor.run { 
                state = .processing
                currentFileIndex = 0
                progress = 0
            }
            
            for (index, imageURL) in allImages.enumerated() {
                if Task.isCancelled { break }
                
                let plyName = imageURL.deletingPathExtension().appendingPathExtension("ply").lastPathComponent
                let dest = outDir.appendingPathComponent(plyName)
                
                // 競合チェック
                if FileManager.default.fileExists(atPath: dest.path) {
                    if collisionOption == .skip {
                        print("Skipping existing file: \(plyName)")
                        await MainActor.run {
                            currentFileIndex = index + 1
                            progress = Double(currentFileIndex) / Double(totalFiles)
                        }
                        continue
                    }
                    // Overwrite の場合はそのまま続行
                }
                
                await MainActor.run {
                    currentFileIndex = index + 1
                    progress = Double(index) / Double(totalFiles) // ファイル開始時点のプログレス
                    statusMessage = String(localized: "batch_status_processing \(currentFileIndex) \(totalFiles)")
                }
                
                do {
                    // runnerの既存のprocessメソッドを使用。内部で isProcessing を管理しているため、
                    // ここでは await して完了を待つ。
                    try await runner.process(imageURL: imageURL, outputPath: dest, blackPoint: AppSettings.shared.blackPoint)
                } catch {
                    print("Error processing \(imageURL.lastPathComponent): \(error)")
                    // 個別エラーはログに出すが、バッチは続行
                }
                
                await MainActor.run {
                    progress = Double(currentFileIndex) / Double(totalFiles)
                }
            }
            
            await MainActor.run {
                if Task.isCancelled {
                    state = .cancelled
                    statusMessage = ""
                } else {
                    state = .completed
                    statusMessage = String(localized: "batch_status_completed")
                }
                isProcessing = false
                // 一括変換の終了後、設定に応じてAIモデルを解放
                runner.releaseModelsIfConfigured()
            }
        }
        isProcessing = true
    }
    
    func stop() {
        processingTask?.cancel()
        statusMessage = String(localized: "batch_status_stopping")
        isProcessing = false
    }
    
    // UI側の管理用フラグ
    @Published var isProcessing: Bool = false {
        didSet {
            let value = isProcessing
            DispatchQueue.main.async {
                AppSettings.shared.isBatchProcessing = value
            }
        }
    }
    
    deinit {
        DispatchQueue.main.async {
            AppSettings.shared.isBatchProcessing = false
        }
    }
}
