import Foundation
import Combine
import SwiftUI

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
    
    /// 現在のアプリケーションのバージョンを取得 (Info.plist から取得、取得できない場合は v1.0.8 をフォールバック)
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.8"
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
