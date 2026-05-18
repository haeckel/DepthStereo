import Foundation
import SwiftUI
import Combine

/// Hugging Face からモデルをダウンロードするためのユーティリティ
class ModelDownloader: NSObject, ObservableObject {
    @Published var isDownloading = false
    @Published var progress: Double = 0.0
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var downloadPath: String = ""
    
    private var totalBytes: Int64 = 0
    private var bytesFromFinishedFiles: Int64 = 0
    private var cancellables = Set<AnyCancellable>()
    
    private let repoId = "pearsonkyle/Sharp-coreml"
    private let modelDir = "sharp.mlpackage"
    
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    
    private var downloadContinuation: CheckedContinuation<URL, Error>?
    
    struct HFFile: Codable {
        let path: String
        let type: String
        let size: Int64
    }
    
    override init() {
        super.init()
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let v1Root = appSupport.appendingPathComponent("SHARP", isDirectory: true)
        let v2Root = appSupport.appendingPathComponent("MLSharp", isDirectory: true)
        let v3Root = appSupport.appendingPathComponent("MotionSplat", isDirectory: true)
        let v4Root = appSupport.appendingPathComponent("SplatStereo", isDirectory: true)
        
        // Migration: SHARP/MLSharp/MotionSplat -> SplatStereo
        let sourceURL = fm.fileExists(atPath: v3Root.path) ? v3Root : (fm.fileExists(atPath: v2Root.path) ? v2Root : (fm.fileExists(atPath: v1Root.path) ? v1Root : nil))
        
        if let source = sourceURL, !fm.fileExists(atPath: v4Root.path) {
            print("Migrating data from \(source.lastPathComponent) to SplatStereo...")
            try? fm.moveItem(at: source, to: v4Root)
            
            // Update saved path in settings if it points to an old location
            let settings = AppSettings.shared
            let oldPaths = ["/SHARP/", "/MLSharp/", "/MotionSplat/"]
            for old in oldPaths {
                if settings.modelPath.contains(old) {
                    settings.modelPath = settings.modelPath.replacingOccurrences(of: old, with: "/SplatStereo/")
                }
            }
        }
        
        let targetRoot = v4Root.appendingPathComponent("Models", isDirectory: true)
        self.downloadPath = targetRoot.appendingPathComponent(modelDir, isDirectory: true).path
    }
    
    /// モデルのダウンロードを開始する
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
        totalBytes = files.reduce(0) { $0 + $1.size }
        bytesFromFinishedFiles = 0
        
        let targetRoot = URL(fileURLWithPath: downloadPath).deletingLastPathComponent()
        
        // ディレクトリ作成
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
                    
                    // ダウンロード開始 (Delegate経由で進捗取得)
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
        print("ModelDownloader Error: \(message)")
    }
}

extension ModelDownloader: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // 一時ファイルを安全な場所にコピーして返す (moveItemは後で行うので、ここでは完了を通知)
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

/// アプリケーションのアップデートチェックと情報管理を行うシングルトンクラス
class UpdateManager: ObservableObject {
    static let shared = UpdateManager()
    
    @Published var isChecking = false
    @Published var updateAvailable = false
    @Published var latestMetadata: UpdateMetadata?
    @Published var errorMessage: String?
    
    private var cancellables = Set<AnyCancellable>()
    
    // バージョン更新メタデータを配置するサーバーのURL
    private let updateUrl = "https://splatstereo.p-media.jp/update.json"
    
    struct UpdateMetadata: Codable {
        let latestVersion: String
        let releaseDate: String
        let downloadUrl: String
        let changelog: [String: String]
        let minimumSupportedVersion: String
        
        enum CodingKeys: String, CodingKey {
            case latestVersion = "latest_version"
            case releaseDate = "release_date"
            case downloadUrl = "download_url"
            case changelog
            case minimumSupportedVersion = "minimum_supported_version"
        }
    }
    
    private init() {}
    
    /// 現在のアプリケーションのバージョンを取得 (Info.plist から取得、取得できない場合は v1.1.5 をフォールバック)
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.5"
    }
    
    /// アップデート情報のチェック処理
    func checkForUpdates() {
        guard !isChecking else { return }
        
        isChecking = true
        errorMessage = nil
        
        guard let url = URL(string: updateUrl) else {
            isChecking = false
            return
        }
        
        URLSession.shared.dataTaskPublisher(for: url)
            .map { $0.data }
            .decode(type: UpdateMetadata.self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completionStatus in
                self.isChecking = false
                if case .failure(let error) = completionStatus {
                    self.errorMessage = error.localizedDescription
                    print("[UpdateManager] Error checking updates: \(error.localizedDescription)")
                }
            }, receiveValue: { metadata in
                self.latestMetadata = metadata
                self.validateVersion(metadata: metadata)
            })
            .store(in: &cancellables)
    }
    
    /// 取得したメタデータと現在のアプリバージョンを検証する
    private func validateVersion(metadata: UpdateMetadata) {
        let current = currentVersion
        let latest = metadata.latestVersion
        
        // ユーザーが以前に「このバージョンを無視する」と選択したバージョン
        let skippedVersion = UserDefaults.standard.string(forKey: "SplatStereo_SkippedVersion") ?? ""
        
        if latest == skippedVersion {
            self.updateAvailable = false
            return
        }
        
        // バージョン比較 (最新バージョンが現在より新しいか)
        if compareVersion(current: current, latest: latest) {
            self.updateAvailable = true
        } else {
            self.updateAvailable = false
        }
    }
    
    /// セマンティックバージョンの比較ロジック (current < latest の場合に true を返す)
    private func compareVersion(current: String, latest: String) -> Bool {
        let currentComponents = current.split(separator: ".").compactMap { Int($0) }
        let latestComponents = latest.split(separator: ".").compactMap { Int($0) }
        
        let maxLength = max(currentComponents.count, latestComponents.count)
        for i in 0..<maxLength {
            let curr = i < currentComponents.count ? currentComponents[i] : 0
            let lat = i < latestComponents.count ? latestComponents[i] : 0
            if curr < lat { return true }
            if curr > lat { return false }
        }
        return false
    }
    
    /// 特定のバージョンを無視（スキップ）するように永続化保存する
    func skipVersion(_ version: String) {
        UserDefaults.standard.set(version, forKey: "SplatStereo_SkippedVersion")
        self.updateAvailable = false
    }
}


