import Foundation
import SwiftUI
import Combine

/// InfiniSplat v1 (ZJU3DV / Surface-aligned 3DGS) の推論を管理するランナークラス
class InfiniSplatRunner: ObservableObject {
    static let shared = InfiniSplatRunner()

    @Published var isProcessing: Bool = false
    @Published var progressMessage: String = ""
    @Published var isDownloadingModel: Bool = false
    @Published var downloadProgress: Double = 0.0
    @Published var downloadStatusMessage: String = ""

    private var activeProcess: Process? = nil
    private var downloadTask: URLSessionDownloadTask? = nil

    /// 他のモデル（SHARP, LaMa, DDColor）と共通の Models ディレクトリ (`~/Library/Application Support/SplatStereo/Models`)
    var sharedModelsDirectory: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return appSupport.appendingPathComponent("SplatStereo/Models", isDirectory: true)
    }

    /// 共通 Models ディレクトリ内の標準チェックポイントパス (`.../Models/infinisplat_rgb.ckpt`)
    var standardCheckpointURL: URL? {
        return sharedModelsDirectory?.appendingPathComponent("infinisplat_rgb.ckpt")
    }

    private init() {
        migrateCheckpointToSharedModelsIfNeeded()
    }

    /// 既存の external/... 等にあるチェックポイントを共通の Models ディレクトリへ自動移行（APFSクローン/コピー）
    func migrateCheckpointToSharedModelsIfNeeded() {
        guard let dest = standardCheckpointURL, let modelsDir = sharedModelsDirectory else { return }
        let fileManager = FileManager.default

        // すでに共通ディレクトリに存在していれば完了
        if fileManager.fileExists(atPath: dest.path) {
            return
        }

        // 移行元候補
        var candidates: [URL] = []
        if let root = infiniSplatRootDir {
            candidates.append(root.appendingPathComponent("InfiniSplat_v1/checkpoints/infinisplat_rgb.ckpt"))
            candidates.append(root.appendingPathComponent("checkpoints/infinisplat_rgb.ckpt"))
        }
        candidates.append(URL(fileURLWithPath: "/Users/okano/マイドライブ/DEV/SplatStereo/external/InfiniSplat/InfiniSplat_v1/checkpoints/infinisplat_rgb.ckpt"))

        for src in candidates {
            if fileManager.fileExists(atPath: src.path) {
                do {
                    try fileManager.createDirectory(at: modelsDir, withIntermediateDirectories: true)
                    print("[InfiniSplatRunner] Migrating infinisplat_rgb.ckpt to shared Models directory: \(dest.path)")
                    try fileManager.copyItem(at: src, to: dest)
                    print("[InfiniSplatRunner] Checkpoint successfully copied to shared Models directory.")
                    break
                } catch {
                    print("[InfiniSplatRunner] Failed to copy checkpoint to shared Models: \(error)")
                }
            }
        }
    }

    /// プロジェクトルートまたはバンドル内の InfiniSplat ディレクトリパスを特定
    var infiniSplatRootDir: URL? {
        let fileManager = FileManager.default

        // 1. ユーザー指定のカスタムパス（AppSettings）
        let customPath = AppSettings.shared.infinisplatModelPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customPath.isEmpty {
            let customURL = URL(fileURLWithPath: customPath)
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: customURL.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    if fileManager.fileExists(atPath: customURL.appendingPathComponent("InfiniSplat_v1").path) {
                        return customURL
                    } else if fileManager.fileExists(atPath: customURL.appendingPathComponent("src").path) {
                        return customURL.deletingLastPathComponent()
                    }
                    return customURL
                } else if customURL.pathExtension.lowercased() == "ckpt" {
                    // .ckpt ファイル自体が指定された場合
                    return customURL.deletingLastPathComponent().deletingLastPathComponent()
                }
            }
        }

        // 2. コンパイル時ソースコードパス（#filePath）からの逆算（Xcodeデバッグ時に100%確実に検出）
        let sourceFile = URL(fileURLWithPath: #filePath)
        let projectRoot = sourceFile.deletingLastPathComponent().deletingLastPathComponent()
        let sourceDevPath = projectRoot.appendingPathComponent("external/InfiniSplat", isDirectory: true)
        if fileManager.fileExists(atPath: sourceDevPath.appendingPathComponent("InfiniSplat_v1").path) {
            return sourceDevPath
        }

        // 3. 開発環境の既知絶対パス（ローカル検証環境フォールバック）
        let defaultDevPath = URL(fileURLWithPath: "/Users/okano/マイドライブ/DEV/SplatStereo/external/InfiniSplat")
        if fileManager.fileExists(atPath: defaultDevPath.appendingPathComponent("InfiniSplat_v1").path) {
            return defaultDevPath
        }

        // 4. カレントディレクトリ直下の external/InfiniSplat (CLI実行時)
        let cwd = URL(fileURLWithPath: fileManager.currentDirectoryPath)
        let cwdDevPath = cwd.appendingPathComponent("external/InfiniSplat", isDirectory: true)
        if fileManager.fileExists(atPath: cwdDevPath.appendingPathComponent("InfiniSplat_v1").path) {
            return cwdDevPath
        }

        // 5. Application Support ディレクトリ
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let appSupportPath = appSupport.appendingPathComponent("SplatStereo/InfiniSplat", isDirectory: true)
            if fileManager.fileExists(atPath: appSupportPath.appendingPathComponent("InfiniSplat_v1").path) {
                return appSupportPath
            }
        }

        // 6. アプリバンドル内 Resources (配布時)
        if let bundlePath = Bundle.main.resourceURL?.appendingPathComponent("InfiniSplat", isDirectory: true),
           fileManager.fileExists(atPath: bundlePath.appendingPathComponent("InfiniSplat_v1").path) {
            return bundlePath
        }

        return nil
    }

    /// Python 仮想環境の実行バイナリパス
    var pythonExecutableURL: URL? {
        guard let root = infiniSplatRootDir else { return nil }
        let fileManager = FileManager.default
        let candidates = [
            root.appendingPathComponent(".venv/bin/python"),
            root.appendingPathComponent(".venv/bin/python3"),
            root.appendingPathComponent("venv/bin/python"),
            root.appendingPathComponent("venv/bin/python3")
        ]
        for candidate in candidates {
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    /// チェックポイントファイルのパス
    var checkpointURL: URL? {
        let fileManager = FileManager.default

        // 1. 最優先: 他のモデル（SHARP, LaMa, DDColor）と共通の Models ディレクトリ
        if let standardURL = standardCheckpointURL, fileManager.fileExists(atPath: standardURL.path) {
            return standardURL
        }

        // 2. ユーザーカスタムパスが直接 .ckpt を指している場合
        let customPath = AppSettings.shared.infinisplatModelPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customPath.isEmpty && customPath.hasSuffix(".ckpt") && fileManager.fileExists(atPath: customPath) {
            return URL(fileURLWithPath: customPath)
        }

        // 3. 開発環境 (external/InfiniSplat) フォールバック
        guard let root = infiniSplatRootDir else { return nil }
        let candidates = [
            root.appendingPathComponent("InfiniSplat_v1/checkpoints/infinisplat_rgb.ckpt"),
            root.appendingPathComponent("checkpoints/infinisplat_rgb.ckpt"),
            root.appendingPathComponent("InfiniSplat_v1/infinisplat_rgb.ckpt")
        ]
        for candidate in candidates {
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        // 4. Application Support 内の旧ディレクトリも確認
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let appSupportCkpt = appSupport.appendingPathComponent("SplatStereo/InfiniSplat/InfiniSplat_v1/checkpoints/infinisplat_rgb.ckpt")
            if fileManager.fileExists(atPath: appSupportCkpt.path) {
                return appSupportCkpt
            }
        }

        return nil
    }

    /// InfiniSplat の実行環境（Python + 重み）が揃っているか
    var isEnvironmentReady: Bool {
        return pythonExecutableURL != nil && checkpointURL != nil
    }

    /// ユーザー向けステータス文言
    var statusSummary: String {
        if isEnvironmentReady {
            return String(localized: "engine_infinisplat_ready")
        } else if pythonExecutableURL == nil && checkpointURL == nil {
            return String(localized: "infinisplat_status_not_found")
        } else if pythonExecutableURL == nil {
            return String(localized: "infinisplat_status_no_python")
        } else {
            return String(localized: "infinisplat_status_no_ckpt")
        }
    }

    /// フォルダ選択ダイアログで手動設定
    func selectCustomDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "infinisplat_select_folder_message")
        panel.prompt = String(localized: "choose_button")
        
        if panel.runModal() == .OK, let selectedURL = panel.url {
            AppSettings.shared.infinisplatModelPath = selectedURL.path
            objectWillChange.send()
        }
    }

    /// チェックポイントファイルのサイズ文字列（例: "3.14 GB"）
    var checkpointFileSizeString: String? {
        guard let ckpt = checkpointURL else { return nil }
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: ckpt.path),
              let size = attrs[.size] as? Int64 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }

    /// Finder でモデルファイルの保存場所を表示
    func revealInFinder() {
        if let ckpt = checkpointURL {
            NSWorkspace.shared.selectFile(ckpt.path, inFileViewerRootedAtPath: ckpt.deletingLastPathComponent().path)
        } else if let modelsDir = sharedModelsDirectory {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: modelsDir.path)
        } else if let root = infiniSplatRootDir {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: root.path)
        }
    }

    /// 実行中のプロセスを安全にキャンセル
    func cancel() {
        if let process = activeProcess, process.isRunning {
            process.terminate()
            activeProcess = nil
        }
        if let task = downloadTask {
            task.cancel()
            downloadTask = nil
        }
        Task { @MainActor in
            self.isProcessing = false
            self.progressMessage = ""
            self.isDownloadingModel = false
            self.downloadStatusMessage = ""
        }
    }

    /// Hugging Face から共通の Models ディレクトリへチェックポイント (約3.14GB) をダウンロード
    func downloadCheckpoint() async throws {
        let fileManager = FileManager.default
        guard let downloadTargetDir = sharedModelsDirectory else {
            throw NSError(domain: "InfiniSplatRunner", code: -1, userInfo: [NSLocalizedDescriptionKey: "Shared Models directory not found"])
        }

        try fileManager.createDirectory(at: downloadTargetDir, withIntermediateDirectories: true)
        let finalCkptURL = downloadTargetDir.appendingPathComponent("infinisplat_rgb.ckpt")

        await MainActor.run {
            self.isDownloadingModel = true
            self.downloadProgress = 0.0
            self.downloadStatusMessage = String(localized: "infinisplat_downloading")
        }

        defer {
            Task { @MainActor in
                self.isDownloadingModel = false
            }
        }

        guard let hfURL = URL(string: "https://huggingface.co/zju3dv/InfiniSplat/resolve/main/infinisplat_rgb.ckpt") else { return }

        let delegate = DownloadProgressDelegate { [weak self] progress, bytesReceived, totalBytes in
            Task { @MainActor in
                self?.downloadProgress = progress
                let mbReceived = Double(bytesReceived) / (1024 * 1024)
                let mbTotal = Double(totalBytes) / (1024 * 1024)
                if totalBytes > 0 {
                    self?.downloadStatusMessage = String(format: "%.1f MB / %.1f MB (%.0f%%)", mbReceived, mbTotal, progress * 100)
                } else {
                    self?.downloadStatusMessage = String(format: "%.1f MB", mbReceived)
                }
            }
        }

        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let (tempDownloadedURL, _) = try await session.download(from: hfURL)

        if fileManager.fileExists(atPath: finalCkptURL.path) {
            try fileManager.removeItem(at: finalCkptURL)
        }
        try fileManager.moveItem(at: tempDownloadedURL, to: finalCkptURL)

        await MainActor.run {
            self.objectWillChange.send()
        }
    }

    /// InfiniSplat による 3DGS 生成処理を実行
    func process(
        imageURL: URL,
        outputPath: URL,
        precomputedOutpaintURL: URL? = nil,
        outpaintMode: OutpaintEngineMode? = nil,
        outpaintMargin: Double? = nil
    ) async throws {
        await MainActor.run {
            self.isProcessing = true
            self.progressMessage = String(localized: "msg_preparing_execution")
        }

        defer {
            Task { @MainActor in
                self.isProcessing = false
            }
        }

        guard let root = infiniSplatRootDir,
              let pythonURL = pythonExecutableURL,
              let ckptURL = checkpointURL else {
            throw NSError(
                domain: "InfiniSplatRunner",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "InfiniSplat environment or checkpoint not found."]
            )
        }

        // ⓪ 周辺拡張（Outpainting）が指定されている場合の解決
        var effectiveImageURL = imageURL
        let resolvedMode = outpaintMode ?? (OutpaintEngineMode(rawValue: AppSettings.shared.outpaintMode) ?? .off)
        let resolvedMargin = Float(outpaintMargin ?? AppSettings.shared.outpaintMargin)

        if let precomputed = precomputedOutpaintURL, FileManager.default.fileExists(atPath: precomputed.path) {
            effectiveImageURL = precomputed
        } else if resolvedMode != .off && (resolvedMargin > 0.001 || AppSettings.shared.outpaintAspectTarget != 0) {
            try Task.checkCancellation()
            let direction = OutpaintDirection(rawValue: AppSettings.shared.outpaintDirection) ?? .both
            let outpaintRes = try await OutpaintRunner.shared.generateOutpaintedImage2D(
                sourceImageURL: imageURL,
                mode: resolvedMode,
                direction: direction,
                aspectTarget: AppSettings.shared.outpaintAspectTarget,
                customAspectWidth: AppSettings.shared.outpaintCustomWidth,
                customAspectHeight: AppSettings.shared.outpaintCustomHeight,
                marginRatio: resolvedMargin,
                colorizeMonochrome: AppSettings.shared.outpaintColorizeMonochrome,
                lamaModelPath: AppSettings.shared.lamaModelPath,
                embeddingGemmaPath: AppSettings.shared.embeddingGemmaModelPath
            ) { [weak self] msg in
                Task { @MainActor in
                    self?.progressMessage = msg
                }
            }
            effectiveImageURL = outpaintRes.tempFileURL
        }

        try Task.checkCancellation()

        // ① 一時出力ディレクトリの準備
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("InfiniSplat_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        // ② Process の設定
        let process = Process()
        self.activeProcess = process

        process.executableURL = pythonURL
        process.currentDirectoryURL = root.appendingPathComponent("InfiniSplat_v1")

        // 引数: infer_batch_images モジュールを呼び出し
        process.arguments = [
            "-m", "src.demo.infer_batch_images",
            "--mode", "rgb",
            "--checkpoint", ckptURL.path,
            "--input", effectiveImageURL.path,
            "--output-dir", tempDir.path,
            "--device", "mps",
            "--no-video",
            "--no-export-html"
        ]

        // Xcode デバッグ / Metal Frame Capture / GPU Validation による汚染環境変数を完全に排除
        // (親プロセスの METAL_DEVICE_WRAPPER_TYPE や DYLD_INSERT_LIBRARIES が混入すると MPS が SIGABRT を起こす)
        var env: [String: String] = [:]
        let parentEnv = ProcessInfo.processInfo.environment

        // 実行に必要なクリーンな基本環境変数のみを引き継ぐ
        for key in ["HOME", "USER", "SHELL", "TMPDIR", "LANG", "LC_ALL"] {
            if let val = parentEnv[key] {
                env[key] = val
            }
        }

        // PATH の設定（Homebrew やシステムバイナリを網羅）
        let systemPaths = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let parentPath = parentEnv["PATH"] {
            env["PATH"] = "\(parentPath):\(systemPaths)"
        } else {
            env["PATH"] = systemPaths
        }

        // PyTorch MPS 安定化設定
        env["PYTHONUNBUFFERED"] = "1"
        env["MPLCONFIGDIR"] = tempDir.path
        env["PYTORCH_ENABLE_MPS_FALLBACK"] = "1"
        env["PYTORCH_MPS_HIGH_WATERMARK_RATIO"] = "0.0"

        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        var recentErrorLogs: [String] = []
        let logLock = NSLock()

        // 標準出力・エラー出力の監視と進捗メッセージ更新
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.components(separatedBy: .newlines)
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { continue }

                logLock.lock()
                recentErrorLogs.append(trimmed)
                if recentErrorLogs.count > 30 {
                    recentErrorLogs.removeFirst()
                }
                logLock.unlock()

                var userMsg: String? = nil
                if trimmed.contains("Preparing model") {
                    userMsg = String(localized: "msg_infinisplat_loading_model")
                } else if trimmed.contains("Complete") || trimmed.contains("100%") {
                    userMsg = String(localized: "msg_infinisplat_exporting_ply")
                } else if trimmed.contains("Complete ━━━━━━━━") {
                    userMsg = String(localized: "msg_infinisplat_finalizing")
                } else if trimmed.contains("Error") || trimmed.contains("Traceback") {
                    userMsg = trimmed
                }

                if let userMsg = userMsg {
                    Task { @MainActor in
                        self?.progressMessage = userMsg
                    }
                }
            }
        }

        await MainActor.run {
            self.progressMessage = String(localized: "msg_infinisplat_starting")
        }

        // ③ プロセス実行（非同期・キャンセル安全）
        try await withTaskCancellationHandler {
            process.terminate()
        } operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { proc in
                    pipe.fileHandleForReading.readabilityHandler = nil
                    if proc.terminationStatus == 0 {
                        continuation.resume()
                    } else {
                        logLock.lock()
                        let detailedError = recentErrorLogs.suffix(5).joined(separator: "\n")
                        logLock.unlock()
                        let errDesc = detailedError.isEmpty ? "InfiniSplat process terminated with code \(proc.terminationStatus)" : detailedError
                        continuation.resume(throwing: NSError(
                            domain: "InfiniSplatRunner",
                            code: Int(proc.terminationStatus),
                            userInfo: [NSLocalizedDescriptionKey: errDesc]
                        ))
                    }
                }

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        self.activeProcess = nil

        // ④ 生成された PLY ファイルの探索と指定先へのコピー
        let fileManager = FileManager.default
        let enumerator = fileManager.enumerator(at: tempDir, includingPropertiesForKeys: nil)
        var generatedPLYURL: URL? = nil

        while let fileURL = enumerator?.nextObject() as? URL {
            if fileURL.pathExtension.lowercased() == "ply" {
                generatedPLYURL = fileURL
                break
            }
        }

        guard let srcPLY = generatedPLYURL else {
            throw NSError(
                domain: "InfiniSplatRunner",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "No .ply file was produced by InfiniSplat."]
            )
        }

        // 既存ファイルを削除してからコピー
        if fileManager.fileExists(atPath: outputPath.path) {
            try fileManager.removeItem(at: outputPath)
        }
        try fileManager.copyItem(at: srcPLY, to: outputPath)

        await MainActor.run {
            self.progressMessage = String(localized: "msg_finished")
        }
    }
}

/// URLSession ダウンロードの進捗通知用デリゲート
private class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate {
    let onProgress: (Double, Int64, Int64) -> Void

    init(onProgress: @escaping (Double, Int64, Int64) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // 完了ハンドリングは async/await の download(from:) で行われる
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0.0
        onProgress(progress, totalBytesWritten, totalBytesExpectedToWrite)
    }
}
