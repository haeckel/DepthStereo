import SwiftUI
import Combine
import os

/// アプリケーションのアップデートチェックと情報管理を行うシングルトンクラス
class UpdateManager: ObservableObject {
    static let shared = UpdateManager()
    
    @Published var isChecking = false
    @Published var updateAvailable = false
    @Published var latestMetadata: UpdateMetadata?
    @Published var errorMessage: String?
    
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "jp.p-media.SplatStereo", category: "UpdateManager")
    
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
    
    /// 現在のアプリケーションのバージョンを取得 (Info.plist から取得、取得できない場合は v1.0.0 をフォールバック)
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    
    /// アップデート情報のチェック処理
    func checkForUpdates() {
        guard !isChecking else { 
            logger.info("checkForUpdates: Already checking.")
            return 
        }
        
        isChecking = true
        errorMessage = nil
        
        guard let url = URL(string: updateUrl) else {
            logger.error("checkForUpdates: Invalid URL: \(self.updateUrl)")
            isChecking = false
            return
        }
        
        logger.info("checkForUpdates: Fetching from \(self.updateUrl) ...")
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 15.0
        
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
                    self.errorMessage = errorDesc
                    self.logger.error("Error checking updates: \(errorDesc)")
                }
            }, receiveValue: { metadata in
                self.logger.info("checkForUpdates: Received metadata. latestVersion=\(metadata.latestVersion)")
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
        
        logger.info("validateVersion:")
        logger.info("  - currentVersion (Bundle.main): \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "nil")")
        logger.info("  - currentVersion (Fallback used): \(current)")
        logger.info("  - latestVersion (Server): \(latest)")
        logger.info("  - skippedVersion (UserDefaults): \(skippedVersion)")
        
        if latest == skippedVersion {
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

/// アップデート情報を表示するシートUI（美麗なパレスチナ国旗グラデーションおよびダークモード対応）
struct UpdateNotificationSheet: View {
    @ObservedObject var manager = UpdateManager.shared
    @Environment(\.dismiss) var dismiss
    @State private var isHoveringInstall = false
    @State private var isHoveringLater = false
    @State private var isHoveringSkip = false
    
    var body: some View {
        VStack(spacing: 16) {
            // ヘッダー部：美麗なグラデーションとアイコン
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [.palestineGreen, .palestineRed],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 72, height: 72)
                        .blur(radius: 6)
                        .opacity(0.8)
                    
                    Circle()
                        .fill(Color(red: 0.1, green: 0.1, blue: 0.12))
                        .frame(width: 68, height: 68)
                    
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(LinearGradient(
                            colors: [.palestineGreen, Color(red: 0.9, green: 0.2, blue: 0.3)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                }
                .padding(.top, 8)
                
                Text(String(localized: "update_available_title"))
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
            
            Spacer(minLength: 0)
            
            // アクションボタン（パレスチナ国旗カラー＆マイクロインタラクション）
            VStack(spacing: 10) {
                // 今すぐダウンロード（パレスチナ・グリーン）
                Button(action: {
                    if let urlStr = manager.latestMetadata?.downloadUrl, let url = URL(string: urlStr) {
                        NSWorkspace.shared.open(url)
                    }
                    dismiss()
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
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(width: 440, height: 500)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10)) // プレミアムな超ディープダーク背景
    }
}
