import SwiftUI
import Combine
import os

/// アプリケーションのアップデートチェックと情報管理、およびアプリ内ダウンロードを行うシングルトンクラス
class UpdateManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = UpdateManager()
    
    @Published var isChecking = false
    @Published var updateAvailable = false
    @Published var isUpToDateAlert = false
    @Published var latestMetadata: UpdateMetadata?
    @Published var errorMessage: String?
    
    // アプリ内ダウンロード進行管理用
    @Published var isDownloading = false
    @Published var isDownloadReady = false
    @Published var downloadProgress: Double = 0.0
    @Published var downloadBytesString: String = ""
    @Published var downloadStatusText: String = ""
    
    private var downloadTask: URLSessionDownloadTask?
    private var downloadSession: URLSession?
    
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "jp.p-media.DepthStereo", category: "UpdateManager")
    
    // バージョン更新メタデータを配置するサーバーのURL
    private let updateUrl = "https://depthstereo.p-media.jp/update.json"
    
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
    
    private override init() {
        super.init()
    }
    
    /// 現在のアプリケーションのバージョンを取得 (Info.plist から取得、取得できない場合は v0.1.3 をフォールバック)
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.3"
    }
    
    /// アップデート情報のチェック処理
    func checkForUpdates(isUserInitiated: Bool = false) {
        guard !isChecking else { 
            logger.info("checkForUpdates: Already checking.")
            return 
        }
        
        isChecking = true
        if isUserInitiated {
            errorMessage = nil
            isUpToDateAlert = false
        }
        
        guard let url = URL(string: updateUrl) else {
            logger.error("checkForUpdates: Invalid URL: \(self.updateUrl)")
            isChecking = false
            if isUserInitiated {
                errorMessage = "Invalid update URL: \(self.updateUrl)"
            }
            return
        }
        
        logger.info("checkForUpdates: Fetching from \(self.updateUrl) ... (isUserInitiated: \(isUserInitiated))")
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 10.0
        
        URLSession.shared.dataTaskPublisher(for: request)
            .map { $0.data }
            .decode(type: UpdateMetadata.self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completionStatus in
                self.isChecking = false
                switch completionStatus {
                case .finished:
                    self.logger.info("checkForUpdates: Successfully finished fetching.")
                case .failure(let error):
                    let errorDesc = error.localizedDescription
                    if isUserInitiated {
                        self.errorMessage = errorDesc
                    }
                    self.logger.error("Error checking updates: \(errorDesc)")
                }
            }, receiveValue: { metadata in
                self.logger.info("checkForUpdates: Received metadata. latestVersion=\(metadata.latestVersion)")
                self.latestMetadata = metadata
                self.validateVersion(metadata: metadata, isUserInitiated: isUserInitiated)
            })
            .store(in: &cancellables)
    }
    
    /// 取得したメタデータと現在のアプリバージョンを検証する
    private func validateVersion(metadata: UpdateMetadata, isUserInitiated: Bool) {
        let current = currentVersion
        let latest = metadata.latestVersion
        
        // ユーザーが以前に「このバージョンを無視する」と選択したバージョン
        let skippedVersion = UserDefaults.standard.string(forKey: "DepthStereo_SkippedVersion") ?? ""
        
        logger.info("validateVersion:")
        logger.info("  - currentVersion (Bundle.main): \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "nil")")
        logger.info("  - currentVersion (Fallback used): \(current)")
        logger.info("  - latestVersion (Server): \(latest)")
        logger.info("  - skippedVersion (UserDefaults): \(skippedVersion)")
        
        // 自動チェック時のみスキップ判定を適用（手動チェック時はスキップをバイパスして通知）
        if !isUserInitiated && latest == skippedVersion {
            logger.info("validateVersion: Ignored because version is skipped.")
            self.updateAvailable = false
            return
        }
        
        // バージョン比較 (最新バージョンが現在より新しいか)
        if compareVersion(current: current, latest: latest) {
            logger.info("validateVersion: Update is available!")
            self.updateAvailable = true
        } else {
            logger.info("validateVersion: No update needed (current >= latest).")
            self.updateAvailable = false
            if isUserInitiated {
                self.isUpToDateAlert = true
            }
        }
    }
    
    /// セマンティックバージョンの比較ロジック (current < latest の場合に true を返す)
    /// 'v' 接頭辞や余分な空白文字をサニタイズして堅牢に比較する
    private func compareVersion(current: String, latest: String) -> Bool {
        let cleanCurrent = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        let cleanLatest = latest.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        
        let currentComponents = cleanCurrent.split(separator: ".").compactMap { Int($0) }
        let latestComponents = cleanLatest.split(separator: ".").compactMap { Int($0) }
        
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
        UserDefaults.standard.set(version, forKey: "DepthStereo_SkippedVersion")
        self.updateAvailable = false
    }
    
    // MARK: - アプリ内ダウンロード機能
    
    /// アプリ内でDMGインストーラの直接ダウンロードを開始する
    func startDownload() {
        guard !isDownloading else { return }
        guard let urlStr = latestMetadata?.downloadUrl, let url = URL(string: urlStr) else {
            logger.error("startDownload: Invalid download URL.")
            errorMessage = "Invalid download URL"
            return
        }
        
        isDownloading = true
        isDownloadReady = false
        downloadProgress = 0.0
        downloadBytesString = ""
        downloadStatusText = String(localized: "update_downloading")
        errorMessage = nil
        
        let config = URLSessionConfiguration.default
        let session = URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
        self.downloadSession = session
        
        let task = session.downloadTask(with: url)
        self.downloadTask = task
        task.resume()
        logger.info("startDownload: Started downloading from \(urlStr)")
    }
    
    /// ダウンロード処理をキャンセルする
    func cancelDownload() {
        logger.info("cancelDownload: User cancelled download.")
        downloadTask?.cancel()
        downloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        isDownloading = false
        isDownloadReady = false
        downloadProgress = 0.0
        downloadBytesString = ""
        downloadStatusText = ""
    }
    
    /// インストーラ（DMG）による上書き更新を可能にするため、アプリを安全かつ確実に終了する
    func quitApp() {
        logger.info("quitApp: Terminating application to allow installer overwrite.")
        
        // 1. GPU クリーンアップ等の終了前通知を発行
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        
        // 2. モーダルシート等の影響を避けて確実にプロセスを終了
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApp.terminate(nil)
            
            // 万一 terminate がブロックまたは遅延した場合の確実なプロセス終了フォールバック
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                exit(0)
            }
        }
    }
    
    // MARK: - URLSessionDownloadDelegate
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async {
            if totalBytesExpectedToWrite > 0 {
                self.downloadProgress = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
                let writtenMB = Double(totalBytesWritten) / (1024.0 * 1024.0)
                let totalMB = Double(totalBytesExpectedToWrite) / (1024.0 * 1024.0)
                self.downloadBytesString = String(format: "%.1f MB / %.1f MB", writtenMB, totalMB)
            } else {
                let writtenMB = Double(totalBytesWritten) / (1024.0 * 1024.0)
                self.downloadBytesString = String(format: "%.1f MB", writtenMB)
            }
        }
    }
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        logger.info("didFinishDownloadingTo: Temporary download file at \(location.path)")
        
        guard let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
            DispatchQueue.main.async {
                self.isDownloading = false
                self.isDownloadReady = false
                self.errorMessage = "Could not locate Downloads directory."
            }
            return
        }
        
        let fileName = downloadTask.originalRequest?.url?.lastPathComponent ?? "DepthStereo.dmg"
        let destinationURL = downloadsDir.appendingPathComponent(fileName)
        
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: location, to: destinationURL)
            logger.info("Moved downloaded file to: \(destinationURL.path)")
        } catch {
            logger.error("Failed to move downloaded file: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self.isDownloading = false
                self.isDownloadReady = false
                self.errorMessage = error.localizedDescription
            }
            return
        }
        
        DispatchQueue.main.async {
            self.isDownloading = false
            self.isDownloadReady = true
            self.downloadProgress = 1.0
            self.downloadStatusText = String(localized: "update_ready_title")
            
            // DMG ファイルをマウントして開く
            self.logger.info("Opening downloaded DMG: \(destinationURL.path)")
            NSWorkspace.shared.open(destinationURL)
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                // ユーザーによる意図的なキャンセル
                return
            }
            logger.error("urlSession didCompleteWithError: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self.isDownloading = false
                self.isDownloadReady = false
                self.errorMessage = error.localizedDescription
            }
        }
    }
}

/// アップデート情報を表示するシートUI（美麗なパレスチナ国旗グラデーションおよびダークモード対応）
struct UpdateNotificationSheet: View {
    @ObservedObject var manager = UpdateManager.shared
    @Environment(\.dismiss) var dismiss
    @State private var isHoveringInstall = false
    @State private var isHoveringLater = false
    @State private var isHoveringSkip = false
    @State private var isHoveringQuit = false
    @State private var isHoveringClose = false
    
    var body: some View {
        VStack(spacing: 16) {
            // ヘッダー部：美麗なグラデーションとアイコン
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [.palestineGreen, manager.isDownloadReady ? Color.palestineGreen : .palestineRed],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 72, height: 72)
                        .blur(radius: 6)
                        .opacity(0.8)
                    
                    Circle()
                        .fill(Color(red: 0.1, green: 0.1, blue: 0.12))
                        .frame(width: 68, height: 68)
                    
                    Image(systemName: manager.isDownloadReady ? "checkmark.circle.fill" : "arrow.up.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(LinearGradient(
                            colors: [.palestineGreen, manager.isDownloadReady ? Color(red: 0.3, green: 0.9, blue: 0.5) : Color(red: 0.9, green: 0.2, blue: 0.3)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                }
                .padding(.top, 8)
                
                Text(manager.isDownloadReady ? String(localized: "update_ready_title") : String(localized: "update_available_title"))
                    .font(.system(.title2, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                if let meta = manager.latestMetadata {
                    Text("Version \(meta.latestVersion) (\(meta.releaseDate))")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        .fontWeight(.medium)
                }
            }
            
            Divider()
                .background(Color.white.opacity(0.12))
            
            if manager.isDownloadReady {
                // インストール準備完了案内エリア
                VStack(spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.swap")
                            .foregroundColor(.palestineGreen)
                            .font(.title3)
                        Text(String(localized: "update_ready_instruction"))
                            .font(.system(.body, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.palestineGreen.opacity(0.3), lineWidth: 1)
                    )
                }
                .frame(maxHeight: .infinity, alignment: .center)
            } else {
                // 更新内容（Changelog）スクロールエリア
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.palestineGreen)
                        Text(String(localized: "update_changelog_header"))
                            .font(.system(.headline, design: .rounded))
                            .foregroundColor(.palestineGreen)
                    }
                    
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            let locale = Locale.current.language.languageCode?.identifier ?? "en"
                            let logText = manager.latestMetadata?.changelog[locale] ?? manager.latestMetadata?.changelog["en"] ?? ""
                            
                            Text(logText)
                                .font(.system(.body, design: .rounded))
                                .foregroundColor(.white.opacity(0.85))
                                .lineSpacing(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(12)
                    }
                    .frame(height: 130)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
            }
            
            Spacer(minLength: 0)
            
            // アクションボタン（パレスチナ国旗カラー＆マイクロインタラクション）
            VStack(spacing: 10) {
                if manager.isDownloadReady {
                    // インストール実行案内（アプリ終了ボタン＆後で上書きボタン）
                    Button(action: {
                        manager.quitApp()
                    }) {
                        HStack {
                            Spacer()
                            Image(systemName: "power.circle.fill")
                                .font(.headline)
                            Text(String(localized: "update_btn_quit"))
                                .font(.system(.headline, design: .rounded))
                                .fontWeight(.bold)
                            Spacer()
                        }
                        .foregroundColor(.white)
                        .frame(height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isHoveringQuit ? Color.palestineGreen.opacity(0.85) : Color.palestineGreen)
                                .shadow(color: Color.palestineGreen.opacity(0.3), radius: isHoveringQuit ? 8 : 4, x: 0, y: 2)
                        )
                        .scaleEffect(isHoveringQuit ? 1.01 : 1.0)
                        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isHoveringQuit)
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isHoveringQuit = hovering
                    }
                    
                    Button(action: {
                        dismiss()
                    }) {
                        Text(String(localized: "update_btn_close"))
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.medium)
                            .foregroundColor(.white.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(isHoveringClose ? Color.white.opacity(0.1) : Color.white.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isHoveringClose = hovering
                    }
                } else if manager.isDownloading {
                    // アプリ内ダウンロード進行中表示（プログレスバー＆キャンセル）
                    VStack(spacing: 8) {
                        HStack {
                            Text(manager.downloadStatusText.isEmpty ? String(localized: "update_downloading") : manager.downloadStatusText)
                                .font(.system(.subheadline, design: .rounded))
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                            Spacer()
                            Text("\(Int(manager.downloadProgress * 100))%")
                                .font(.system(.subheadline, design: .monospaced))
                                .fontWeight(.bold)
                                .foregroundColor(.palestineGreen)
                        }
                        
                        // カスタムプログレスバー
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.white.opacity(0.12))
                                    .frame(height: 10)
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(LinearGradient(
                                        colors: [.palestineGreen, Color(red: 0.3, green: 0.85, blue: 0.5)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ))
                                    .frame(width: max(0, min(geo.size.width * CGFloat(manager.downloadProgress), geo.size.width)), height: 10)
                                    .animation(.linear(duration: 0.1), value: manager.downloadProgress)
                            }
                        }
                        .frame(height: 10)
                        
                        HStack {
                            if !manager.downloadBytesString.isEmpty {
                                Text(manager.downloadBytesString)
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            Spacer()
                            Button(action: {
                                manager.cancelDownload()
                            }) {
                                Text(String(localized: "update_cancel"))
                                    .font(.system(.caption, design: .rounded))
                                    .fontWeight(.medium)
                                    .foregroundColor(.palestineRed.opacity(0.9))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                } else {
                    // 今すぐダウンロード（パレスチナ・グリーン）
                    Button(action: {
                        manager.startDownload()
                    }) {
                        HStack {
                            Spacer()
                            Image(systemName: "arrow.down.to.line.circle.fill")
                                .font(.headline)
                            Text(String(localized: "update_btn_install"))
                                .font(.system(.headline, design: .rounded))
                                .fontWeight(.bold)
                            Spacer()
                        }
                        .foregroundColor(.white)
                        .frame(height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isHoveringInstall ? Color.palestineGreen.opacity(0.85) : Color.palestineGreen)
                                .shadow(color: Color.palestineGreen.opacity(0.3), radius: isHoveringInstall ? 8 : 4, x: 0, y: 2)
                        )
                        .scaleEffect(isHoveringInstall ? 1.01 : 1.0)
                        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isHoveringInstall)
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isHoveringInstall = hovering
                    }
                    
                    if let err = manager.errorMessage {
                        Text(err)
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(.palestineRed)
                            .lineLimit(2)
                    }
                    
                    HStack(spacing: 12) {
                        // 後で（セカンダリ・ダークグレー）
                        Button(action: {
                            dismiss()
                        }) {
                            Text(String(localized: "update_btn_later"))
                                .font(.system(.subheadline, design: .rounded))
                                .fontWeight(.medium)
                                .foregroundColor(.white.opacity(0.8))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(isHoveringLater ? Color.white.opacity(0.1) : Color.white.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            isHoveringLater = hovering
                        }
                        
                        // 今回は無視（警告・パレスチナレッド）
                        Button(action: {
                            if let meta = manager.latestMetadata {
                                manager.skipVersion(meta.latestVersion)
                            }
                            dismiss()
                        }) {
                            Text(String(localized: "update_btn_skip"))
                                .font(.system(.subheadline, design: .rounded))
                                .fontWeight(.medium)
                                .foregroundColor(.palestineRed.opacity(isHoveringSkip ? 1.0 : 0.8))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(isHoveringSkip ? Color.palestineRed.opacity(0.12) : Color.white.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            isHoveringSkip = hovering
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(width: 440, height: 500)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10)) // プレミアムな超ディープダーク背景
    }
}
