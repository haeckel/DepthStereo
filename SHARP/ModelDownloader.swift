import Foundation
import SwiftUI
import Combine

/// Hugging Face API のファイル情報 (`type == "directory"` の場合は `size` が省略されるため Optional としてデコード)
struct HFFile: Codable {
    let path: String
    let type: String
    let size: Int64?

    var fileSize: Int64 {
        size ?? 0
    }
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
        totalBytes = max(1, files.reduce(0) { $0 + $1.fileSize })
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
                        self.bytesFromFinishedFiles += file.fileSize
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

// MARK: - Unified Depth Model Downloader (DAv2 / DA3 / MoGe-2 / Depth Pro)

/// Hugging Face から選択された単眼深度推定 Core ML モデル (.mlpackage または .mlpackage.zip) をオンデマンドでダウンロードするユーティリティ
class DepthAnythingModelDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var isDownloading = false
    @Published var downloadingEngine: DepthAnythingRunner.DepthEngine? = nil
    @Published var progress: Double = 0.0
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var downloadPath: String = ""

    private var totalBytes: Int64 = 0
    private var bytesFromFinishedFiles: Int64 = 0
    private var cancellables = Set<AnyCancellable>()

    private var activeRepoId = "apple/coreml-depth-anything-v2-small"
    private var activeModelDir = "DepthAnythingV2SmallF16.mlpackage"

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var downloadContinuation: CheckedContinuation<URL, Error>?

    override init() {
        super.init()
        self.downloadPath = DepthAnythingRunner.defaultSmallModelURL.path
    }

    /// 後方互換メソッド: 現在選択中の深度エンジン（または DAv2 Small）をダウンロード
    func downloadModel(completion: @escaping (String) -> Void) {
        let currentEngine = DepthAnythingRunner.DepthEngine(rawValue: AppSettings.shared.depthModelEngine) ?? .depthAnythingV2Small
        downloadModel(for: currentEngine, completion: completion)
    }

    /// 指定した深度エンジンの Core ML モデルを Hugging Face からダウンロードする
    /// リポジトリルートのファイルツリーから `.mlpackage` バンドルまたは `.zip` アーカイブを自動検出し、
    /// プライマリリポジトリが利用できない場合は候補リポジトリへ自動フォールバックする。
    func downloadModel(for engine: DepthAnythingRunner.DepthEngine, completion: @escaping (String) -> Void) {
        guard !isDownloading else { return }

        isDownloading = true
        downloadingEngine = engine
        progress = 0
        bytesFromFinishedFiles = 0
        errorMessage = nil
        activeRepoId = engine.huggingFaceRepoId
        activeModelDir = engine.primaryPackageName

        let targetRoot = DepthAnythingRunner.defaultModelsDirectory
        let targetPackageURL = targetRoot.appendingPathComponent(engine.primaryPackageName, isDirectory: true)
        self.downloadPath = targetPackageURL.path
        self.statusMessage = String(localized: "msg_fetching_file_list")

        Task {
            await resolveAndDownload(engine: engine, targetRoot: targetRoot, completion: completion)
        }
    }

    private func resolveAndDownload(
        engine: DepthAnythingRunner.DepthEngine,
        targetRoot: URL,
        completion: @escaping (String) -> Void
    ) async {
        let candidateRepos = engine.candidateHuggingFaceRepos
        var lastErrorMsg = "対象モデルファイルが見つかりませんでした"

        for repoId in candidateRepos {
            await MainActor.run {
                self.activeRepoId = repoId
                self.statusMessage = "\(engine.shortLabel) ファイル一覧を取得中 (\(repoId))..."
            }

            let treeUrlStr = "https://huggingface.co/api/models/\(repoId)/tree/main?recursive=true"
            guard let treeUrl = URL(string: treeUrlStr) else { continue }

            do {
                let (data, response) = try await URLSession.shared.data(from: treeUrl)
                if let httpResp = response as? HTTPURLResponse, !(200...299).contains(httpResp.statusCode) {
                    lastErrorMsg = "HTTP \(httpResp.statusCode) (\(repoId))"
                    continue
                }

                let allEntries = try JSONDecoder().decode([HFFile].self, from: data)
                let allFiles = allEntries.filter { $0.type == "file" }

                // 1. リポジトリ内に .mlpackage/ または .mlmodelc/ ディレクトリ配下のファイル群がある場合を優先検索
                if let selectedBundle = selectBestMLPackagePrefix(from: allFiles, for: engine) {
                    let bundleFiles = allFiles.filter { $0.path.hasPrefix(selectedBundle.prefix + "/") }
                    if !bundleFiles.isEmpty {
                        await startBatchDownload(
                            files: bundleFiles,
                            remoteBundlePrefix: selectedBundle.prefix,
                            localPackageName: engine.primaryPackageName,
                            repoId: repoId,
                            engine: engine,
                            completion: completion
                        )
                        return
                    }
                }

                // 2. .mlpackage.zip 等の ZIP アーカイブ配布モデルを検索
                let zipCandidates = allFiles.filter {
                    $0.path.lowercased().hasSuffix(".mlpackage.zip") ||
                    $0.path.lowercased().hasSuffix(".mlmodelc.zip") ||
                    ($0.path.lowercased().hasSuffix(".zip") && $0.fileSize > 10_000_000)
                }
                if let zipEntry = zipCandidates.first(where: { $0.path == engine.remoteZipFileName }) ?? zipCandidates.first {
                    await startZipArchiveDownload(
                        repoId: repoId,
                        zipFilePath: zipEntry.path,
                        expectedSize: zipEntry.fileSize,
                        targetRoot: targetRoot,
                        engine: engine,
                        completion: completion
                    )
                    return
                }

                lastErrorMsg = "Core ML パッケージ (.mlpackage) がリポジトリ内に見つかりませんでした (\(repoId))"
            } catch {
                lastErrorMsg = error.localizedDescription
                continue
            }
        }

        // フォールバックとして remoteZipFileName が明示されている場合は直接ダウンロードを試行
        if let explicitZip = engine.remoteZipFileName {
            await startZipArchiveDownload(
                repoId: engine.huggingFaceRepoId,
                zipFilePath: explicitZip,
                expectedSize: 650_000_000,
                targetRoot: targetRoot,
                engine: engine,
                completion: completion
            )
            return
        }

        let finalErrorMsg = lastErrorMsg
        await MainActor.run {
            self.handleError("\(String(localized: "err_fetch_failed")): \(finalErrorMsg)")
        }
    }

    /// リポジトリ内の全ファイルから最適な `.mlpackage`（または `.mlmodelc`）バンドルのプレフィックスを選択する
    private func selectBestMLPackagePrefix(
        from files: [HFFile],
        for engine: DepthAnythingRunner.DepthEngine
    ) -> (prefix: String, score: Int)? {
        var bundlePrefixes = Set<String>()
        for file in files {
            let components = file.path.split(separator: "/").map(String.init)
            guard components.count >= 2 else { continue }
            var currentPath = ""
            for comp in components.dropLast() {
                currentPath = currentPath.isEmpty ? comp : "\(currentPath)/\(comp)"
                if comp.hasSuffix(".mlpackage") || comp.hasSuffix(".mlmodelc") {
                    bundlePrefixes.insert(currentPath)
                    break
                }
            }
        }

        guard !bundlePrefixes.isEmpty else { return nil }

        let candidateNamesLower = Set(([engine.primaryPackageName] + engine.candidateFileNames).map { $0.lowercased() })

        let scored: [(prefix: String, score: Int)] = bundlePrefixes.map { prefix in
            let bundleName = URL(fileURLWithPath: prefix).lastPathComponent
            let lower = bundleName.lowercased()
            var score = 0
            if lower == engine.primaryPackageName.lowercased() {
                score += 200
            } else if candidateNamesLower.contains(lower) {
                score += 120
            }
            if lower.contains("f16") || lower.contains("fp16") {
                score += 35
            }
            if lower.contains("box") || lower.contains("518x518") || lower.contains("504") {
                score += 25
            }
            if lower.contains("normal") && engine.isMoGeEngine {
                score += 20
            }
            if lower.contains("int4") || lower.contains("int8") || lower.contains("palett") {
                score -= 15
            } else {
                score += 10
            }
            return (prefix, score)
        }

        return scored.max(by: { $0.score < $1.score })
    }

    private func startZipArchiveDownload(
        repoId: String,
        zipFilePath: String,
        expectedSize: Int64,
        targetRoot: URL,
        engine: DepthAnythingRunner.DepthEngine,
        completion: @escaping (String) -> Void
    ) async {
        try? FileManager.default.createDirectory(at: targetRoot, withIntermediateDirectories: true)
        await MainActor.run {
            self.totalBytes = max(1, expectedSize > 0 ? expectedSize : 650_000_000)
            self.bytesFromFinishedFiles = 0
            self.statusMessage = "\(engine.shortLabel) をダウンロード中..."
        }

        do {
            let encodedPath = zipFilePath
                .split(separator: "/")
                .map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
                .joined(separator: "/")
            let downloadUrlStr = "https://huggingface.co/\(repoId)/resolve/main/\(encodedPath)"
            guard let url = URL(string: downloadUrlStr) else {
                throw NSError(domain: "DepthAnythingModelDownloader", code: -1, userInfo: [NSLocalizedDescriptionKey: "無効なダウンロードURLです"])
            }

            let tempZipURL = try await startDownload(from: url)

            await MainActor.run {
                self.statusMessage = "\(engine.shortLabel) を展開中..."
                self.progress = 0.96
            }

            let tempExtractDir = FileManager.default.temporaryDirectory.appendingPathComponent("DepthExtract_\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: tempExtractDir, withIntermediateDirectories: true)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            proc.arguments = ["-x", "-k", tempZipURL.path, tempExtractDir.path]
            try proc.run()
            proc.waitUntilExit()
            try? FileManager.default.removeItem(at: tempZipURL)

            guard proc.terminationStatus == 0 else {
                try? FileManager.default.removeItem(at: tempExtractDir)
                throw NSError(domain: "DepthAnythingModelDownloader", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "ZIPアーカイブの展開に失敗しました"])
            }

            // 展開されたディレクトリ内から .mlpackage または .mlmodelc を探して targetRoot/<primaryPackageName> へ移動
            let extractedPackageURL = Self.findFirstMLBundle(in: tempExtractDir)
            let finalDestURL = targetRoot.appendingPathComponent(engine.primaryPackageName, isDirectory: true)
            if let sourceBundleURL = extractedPackageURL {
                if FileManager.default.fileExists(atPath: finalDestURL.path) {
                    try? FileManager.default.removeItem(at: finalDestURL)
                }
                try FileManager.default.moveItem(at: sourceBundleURL, to: finalDestURL)
            }
            try? FileManager.default.removeItem(at: tempExtractDir)

            await MainActor.run {
                self.isDownloading = false
                self.downloadingEngine = nil
                self.progress = 1.0
                self.statusMessage = String(localized: "msg_download_complete")
                self.objectWillChange.send()
                completion(finalDestURL.path)
            }
        } catch {
            await MainActor.run {
                self.handleError("\(String(localized: "err_download_failed")): \(error.localizedDescription)")
            }
        }
    }

    private static func findFirstMLBundle(in rootURL: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            if ext == "mlpackage" || ext == "mlmodelc" {
                return url
            }
        }
        return nil
    }

    private func startBatchDownload(
        files: [HFFile],
        remoteBundlePrefix: String,
        localPackageName: String,
        repoId: String,
        engine: DepthAnythingRunner.DepthEngine,
        completion: @escaping (String) -> Void
    ) async {
        let total = max(1, files.reduce(0) { $0 + $1.fileSize })
        await MainActor.run {
            self.totalBytes = total
            self.bytesFromFinishedFiles = 0
            self.statusMessage = String(localized: "msg_downloading_files")
        }

        let targetRoot = DepthAnythingRunner.defaultModelsDirectory
        try? FileManager.default.createDirectory(at: targetRoot, withIntermediateDirectories: true)

        do {
            for file in files {
                await MainActor.run {
                    self.statusMessage = "\(engine.shortLabel): \(URL(fileURLWithPath: file.path).lastPathComponent)"
                }

                let encodedRemotePath = file.path
                    .split(separator: "/")
                    .map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
                    .joined(separator: "/")
                let downloadUrlStr = "https://huggingface.co/\(repoId)/resolve/main/\(encodedRemotePath)"
                guard let url = URL(string: downloadUrlStr) else { continue }

                // リモートの <remoteBundlePrefix>/... をローカルの <localPackageName>/... にリマップ
                let relativeInBundle: String
                if file.path.hasPrefix(remoteBundlePrefix + "/") {
                    relativeInBundle = String(file.path.dropFirst(remoteBundlePrefix.count + 1))
                } else {
                    relativeInBundle = file.path
                }
                let localRelativePath = "\(localPackageName)/\(relativeInBundle)"
                let localFileUrl = targetRoot.appendingPathComponent(localRelativePath)
                let localDirUrl = localFileUrl.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: localDirUrl, withIntermediateDirectories: true)

                let tempUrl = try await startDownload(from: url)

                if FileManager.default.fileExists(atPath: localFileUrl.path) {
                    try FileManager.default.removeItem(at: localFileUrl)
                }
                try FileManager.default.moveItem(at: tempUrl, to: localFileUrl)

                await MainActor.run {
                    self.bytesFromFinishedFiles += file.fileSize
                    self.progress = Double(self.bytesFromFinishedFiles) / Double(self.totalBytes)
                }
            }

            let savedPackagePath = targetRoot.appendingPathComponent(localPackageName, isDirectory: true).path
            await MainActor.run {
                self.downloadPath = savedPackagePath
                self.isDownloading = false
                self.downloadingEngine = nil
                self.progress = 1.0
                self.statusMessage = String(localized: "msg_download_complete")
                if engine == .depthAnythingV2Small {
                    AppSettings.shared.depthAnythingModelPath = savedPackagePath
                }
                self.objectWillChange.send()
                completion(savedPackagePath)
            }
        } catch {
            await MainActor.run {
                self.handleError("\(String(localized: "err_download_failed")): \(error.localizedDescription)")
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
        downloadingEngine = nil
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
            if self.bytesFromFinishedFiles == 0 && totalBytesExpectedToWrite > 0 {
                self.totalBytes = totalBytesExpectedToWrite
            }
            let currentTotalWritten = self.bytesFromFinishedFiles + totalBytesWritten
            self.progress = min(0.99, Double(currentTotalWritten) / Double(max(1, self.totalBytes)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            downloadContinuation?.resume(throwing: error)
            downloadContinuation = nil
        }
    }
}





