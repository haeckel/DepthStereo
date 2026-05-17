import SwiftUI

/// アップデート情報がある場合に起動時に表示されるプレミアムな UI シート
struct UpdateNotificationSheet: View {
    @ObservedObject var manager = UpdateManager.shared
    @Environment(\.dismiss) var dismiss
    @State private var isHoveringInstall = false
    @State private var isHoveringLater = false
    @State private var isHoveringSkip = false
    
    var body: some View {
        VStack(spacing: 22) {
            // ヘッダー部：美麗なグラデーションとアイコン
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [.palestineGreen, .palestineRed],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 80, height: 80)
                        .blur(radius: 6)
                        .opacity(0.8)
                    
                    Circle()
                        .fill(Color(red: 0.1, green: 0.1, blue: 0.12))
                        .frame(width: 76, height: 76)
                    
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(LinearGradient(
                            colors: [.palestineGreen, Color(red: 0.9, green: 0.2, blue: 0.3)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                }
                .padding(.top, 14)
                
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
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundColor(.palestineGreen)
                    Text(String(localized: "update_changelog_header"))
                        .font(.system(.headline, design: .rounded))
                        .foregroundColor(.palestineGreen)
                }
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        let locale = Locale.current.language.languageCode?.identifier ?? "en"
                        let logText = manager.latestMetadata?.changelog[locale] ?? manager.latestMetadata?.changelog["en"] ?? ""
                        
                        Text(logText)
                            .font(.system(.body, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                            .lineSpacing(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                }
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
            }
            
            Spacer(minLength: 0)
            
            // アクションボタン（パレスチナ国旗カラー＆マイクロインタラクション）
            VStack(spacing: 12) {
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
                    .frame(height: 44)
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
                            .frame(height: 38)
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
                            .frame(height: 38)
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
        .padding(24)
        .frame(width: 440, height: 490)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10)) // プレミアムな超ディープダーク背景
    }
}
