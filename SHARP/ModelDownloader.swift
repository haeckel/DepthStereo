import Foundation
import SwiftUI
import Combine

/// Hugging Face API のファイル情報
struct HFFile: Codable {
    let path: String
    let type: String
    let size: Int64
}

/// レガシー互換エイリアス（SHARP 3DGS ダウンローダーは廃止され、Depth Anything V2 ダウンローダーに統合）
typealias ModelDownloader = DepthAnythingModelDownloader

// MARK: - Stable Diffusion 1.5 Inpainting Model Downloader

/// Hugging Face から Stable Diffusion 1.5 Inpainting CoreML モデルをダウンロードするためのユーティリティ
class SDInpaintModelDownloader: NSObject, ObservableObject {
    @Published var isDownloading = false
    @Published var progress: Double = 0.0
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var downloadPath: String = ""
    
    private var totalBytes: Int64 = 0
    private var bytesFromFinishedFiles: Int64 = 0
    private var cancellables = Set<AnyCancellable>()
    
    private let repoId = "jc-builds/sd-v1-5-inpainting-coreml"
    
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    
    private var downloadContinuation: CheckedContinuation<URL, Error>?
    
    override init() {
        super.init()
        self.downloadPath = CoreMLSDInpaintRunner.defaultModelsDirectory.path
    }
    
    /// モデルのダウンロードを開始する
    func downloadModel(completion: @escaping (String) -> Void) {
        guard !isDownloading else { return }
        
        isDownloading = true
        progress = 0
        bytesFromFinishedFiles = 0
        errorMessage = nil
        statusMessage = String(localized: "msg_fetching_file_list")
        
        let treeUrl = "https://huggingface.co/api/models/\(repoId)/tree/main?recursive=true"
        
        guard let url = URL(string: treeUrl) else {
            handleError(String(localized: "err_invalid_url"))
            return
        }
        
        URLSession.shared.dataTaskPublisher(for: url)
            .map { $0.data }
            .decode(type: [HFFile].self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completionStatus in
                if case .failure(let error) = completionStatus {
                    self.handleError("\(String(localized: "err_fetch_failed")): \(error.localizedDescription)")
                }
            }, receiveValue: { files in
                // 必要なコンパイル済みモデルと辞書ファイルのみを厳選（重複するzipファイル等は除外）
                let targetPrefixes = ["TextEncoder.mlmodelc/", "Unet.mlmodelc/", "VAEDecoder.mlmodelc/", "VAEEncoder.mlmodelc/"]
                let exactFiles = ["merges.txt", "vocab.json"]
                let filesToDownload = files.filter { file in
                    file.type == "file" && (
                        targetPrefixes.contains(where: { file.path.hasPrefix($0) }) ||
                        exactFiles.contains(file.path)
                    )
                }
                self.startBatchDownload(files: filesToDownload, completion: completion)
            })
            .store(in: &cancellables)
    }
    
    private func startBatchDownload(files: [HFFile], completion: @escaping (String) -> Void) {
        totalBytes = files.reduce(0) { $0 + $1.size }
        bytesFromFinishedFiles = 0
        
        let targetRoot = URL(fileURLWithPath: downloadPath)
        try? FileManager.default.createDirectory(at: targetRoot, withIntermediateDirectories: true)
        
        statusMessage = String(localized: "msg_downloading_files")
        
        Task {
            do {
                for file in files {
                    await MainActor.run {
                        self.statusMessage = "\(String(localized: "msg_downloading")): \(URL(fileURLWithPath: file.path).lastPathComponent)"
                    }
                    
                    let downloadUrlStr = "https://huggingface.co/\(repoId)/resolve/main/\(file.path)"
                    guard let url = URL(string: downloadUrlStr) else { continue }
                    
                    let localFileUrl = targetRoot.appendingPathComponent(file.path)
                    let localDirUrl = localFileUrl.deletingLastPathComponent()
                    try FileManager.default.createDirectory(at: localDirUrl, withIntermediateDirectories: true)
                    
                    let tempUrl = try await startDownload(from: url)
                    
                    if FileManager.default.fileExists(atPath: localFileUrl.path) {
                        try FileManager.default.removeItem(at: localFileUrl)
                    }
                    try FileManager.default.moveItem(at: tempUrl, to: localFileUrl)
                    
                    await MainActor.run {
                        self.bytesFromFinishedFiles += file.size
                        self.progress = Double(self.bytesFromFinishedFiles) / Double(self.totalBytes)
                    }
                }
                
                await MainActor.run {
                    self.isDownloading = false
                    self.statusMessage = String(localized: "msg_download_complete")
                    completion(self.downloadPath)
                }
            } catch {
                await MainActor.run {
                    self.handleError("\(String(localized: "err_download_failed")): \(error.localizedDescription)")
                }
            }
        }
    }
    
    private func startDownload(from url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            self.downloadContinuation = continuation
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }
    
    private func handleError(_ message: String) {
        isDownloading = false
        errorMessage = message
        statusMessage = ""
        print("SDInpaintModelDownloader Error: \(message)")
    }
}

extension SDInpaintModelDownloader: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tempDir = FileManager.default.temporaryDirectory
        let destination = tempDir.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.copyItem(at: location, to: destination)
            downloadContinuation?.resume(returning: destination)
        } catch {
            downloadContinuation?.resume(throwing: error)
        }
        downloadContinuation = nil
    }
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async {
            let currentTotalWritten = self.bytesFromFinishedFiles + totalBytesWritten
            self.progress = Double(currentTotalWritten) / Double(self.totalBytes)
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            downloadContinuation?.resume(throwing: error)
            downloadContinuation = nil
        }
    }
}

// MARK: - Depth Anything V2 Core ML Model Downloader

/// Hugging Face (apple/coreml-depth-anything-v2-small) から Depth Anything V2 Core ML モデルをダウンロードするユーティリティ
class DepthAnythingModelDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var isDownloading = false
    @Published var progress: Double = 0.0
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var downloadPath: String = ""

    private var totalBytes: Int64 = 0
    private var bytesFromFinishedFiles: Int64 = 0
    private var cancellables = Set<AnyCancellable>()

    private let repoId = "apple/coreml-depth-anything-v2-small"
    private let modelDir = "DepthAnythingV2SmallF16.mlpackage"

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var downloadContinuation: CheckedContinuation<URL, Error>?

    override init() {
        super.init()
        self.downloadPath = DepthAnythingRunner.defaultSmallModelURL.path
    }

    func downloadModel(completion: @escaping (String) -> Void) {
        guard !isDownloading else { return }

        isDownloading = true
        progress = 0
        bytesFromFinishedFiles = 0
        errorMessage = nil
        statusMessage = String(localized: "msg_fetching_file_list")

        let treeUrl = "https://huggingface.co/api/models/\(repoId)/tree/main/\(modelDir)?recursive=true"
        guard let url = URL(string: treeUrl) else {
            handleError(String(localized: "err_invalid_url"))
            return
        }

        URLSession.shared.dataTaskPublisher(for: url)
            .map { $0.data }
            .decode(type: [HFFile].self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completionStatus in
                if case .failure(let error) = completionStatus {
                    self.handleError("\(String(localized: "err_fetch_failed")): \(error.localizedDescription)")
                }
            }, receiveValue: { files in
                let filesToDownload = files.filter { $0.type == "file" }
                self.startBatchDownload(files: filesToDownload, completion: completion)
            })
            .store(in: &cancellables)
    }

    private func startBatchDownload(files: [HFFile], completion: @escaping (String) -> Void) {
        totalBytes = max(1, files.reduce(0) { $0 + $1.size })
        bytesFromFinishedFiles = 0

        let targetRoot = DepthAnythingRunner.defaultModelsDirectory
        try? FileManager.default.createDirectory(at: targetRoot, withIntermediateDirectories: true)

        statusMessage = String(localized: "msg_downloading_files")

        Task {
            do {
                for file in files {
                    await MainActor.run {
                        self.statusMessage = "\(String(localized: "msg_downloading")): \(URL(fileURLWithPath: file.path).lastPathComponent)"
                    }

                    let downloadUrlStr = "https://huggingface.co/\(repoId)/resolve/main/\(file.path)"
                    guard let url = URL(string: downloadUrlStr) else { continue }

                    let localFileUrl = targetRoot.appendingPathComponent(file.path)
                    let localDirUrl = localFileUrl.deletingLastPathComponent()
                    try FileManager.default.createDirectory(at: localDirUrl, withIntermediateDirectories: true)

                    let tempUrl = try await startDownload(from: url)

                    if FileManager.default.fileExists(atPath: localFileUrl.path) {
                        try FileManager.default.removeItem(at: localFileUrl)
                    }
                    try FileManager.default.moveItem(at: tempUrl, to: localFileUrl)

                    await MainActor.run {
                        self.bytesFromFinishedFiles += file.size
                        self.progress = Double(self.bytesFromFinishedFiles) / Double(self.totalBytes)
                    }
                }

                await MainActor.run {
                    self.isDownloading = false
                    self.statusMessage = String(localized: "msg_download_complete")
                    AppSettings.shared.depthAnythingModelPath = self.downloadPath
                    completion(self.downloadPath)
                }
            } catch {
                await MainActor.run {
                    self.handleError("\(String(localized: "err_download_failed")): \(error.localizedDescription)")
                }
            }
        }
    }

    private func startDownload(from url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            self.downloadContinuation = continuation
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }

    private func handleError(_ message: String) {
        isDownloading = false
        errorMessage = message
        statusMessage = ""
        print("DepthAnythingModelDownloader Error: \(message)")
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tempDir = FileManager.default.temporaryDirectory
        let destination = tempDir.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.copyItem(at: location, to: destination)
            downloadContinuation?.resume(returning: destination)
        } catch {
            downloadContinuation?.resume(throwing: error)
        }
        downloadContinuation = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async {
            let currentTotalWritten = self.bytesFromFinishedFiles + totalBytesWritten
            self.progress = Double(currentTotalWritten) / Double(max(1, self.totalBytes))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            downloadContinuation?.resume(throwing: error)
            downloadContinuation = nil
        }
    }
}





