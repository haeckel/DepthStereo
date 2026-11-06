import SwiftUI
import AppKit

/// DepthStereo 専用：デプスマップ可視化切替 ＆ Depth Anything V2 (Core ML) エンジン管理セクション
struct DepthVisualizationSectionView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var depthRunner = DepthAnythingRunner.shared
    @StateObject private var downloader = DepthAnythingModelDownloader()

    var currentModelURL: URL?
    var onReloadDepthRequested: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("デプスマップ確認・AI深度エンジン", systemImage: "square.3.layers.3d.down.right")
                    .appSemanticFont(.headline, weight: .bold)
                    .foregroundColor(.primary)
                Spacer()
                if depthRunner.lastInferenceTimeMs > 0 {
                    Text(String(format: "%.0f ms", depthRunner.lastInferenceTimeMs))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.brightTeal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.brightTeal.opacity(0.15))
                        .cornerRadius(4)
                }
            }

            // 1. デプス可視化モード切替 (RGB / Turbo / Grayscale)
            Picker("", selection: $settings.depthVisualizationMode) {
                Text("通常 RGB").tag(0)
                Text("Turbo 深度").tag(1)
                Text("白黒 Depth").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // 2. AI深度エンジン切替 (Depth Anything V2 vs Apple Depth Pro 1536px)
            Picker("深度エンジン", selection: $settings.depthModelEngine) {
                Text("⚡️ DAv2 Small").tag(0)
                Text("💎 Depth Pro (1536px)").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: settings.depthModelEngine) { _ in
                onReloadDepthRequested?()
            }

            // 3. 現在の深度エンジン状態 & Core ML モデル導入カード
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.depthModelEngine == 1 && DepthAnythingRunner.isDepthProInstalled
                              ? Color.blue
                              : (settings.isDepthAnythingModelInstalled ? Color.green : Color.orange))
                        .frame(width: 7, height: 7)
                    Text(settings.depthModelEngine == 1 && DepthAnythingRunner.isDepthProInstalled
                         ? "Apple Depth Pro (1536px) 稼働中"
                         : (settings.isDepthAnythingModelInstalled
                            ? "Depth Anything V2 Small (Core ML) 稼働中"
                            : "Vision ネイティブ深度 (Core ML未導入)"))
                        .appSemanticFont(.caption, weight: .semibold)
                        .foregroundColor(.secondary)
                    Spacer()
                    if let url = currentModelURL, MetalSceneRenderer.isImageFile(url) {
                        Button(action: {
                            onReloadDepthRequested?()
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise")
                                Text("再推論")
                            }
                            .font(.system(size: 10, weight: .bold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }

                if !settings.isDepthAnythingModelInstalled {
                    if downloader.isDownloading {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: downloader.progress)
                                .tint(.brightBlue)
                            Text(downloader.statusMessage)
                                .appSemanticFont(.caption2)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        Button(action: {
                            downloader.downloadModel { _ in
                                onReloadDepthRequested?()
                            }
                        }) {
                            HStack {
                                Image(systemName: "arrow.down.circle.fill")
                                Text("Depth Anything V2 (Core ML) をダウンロード")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.darkBlue)
                        .controlSize(.small)
                    }

                    if let err = downloader.errorMessage {
                        Text(err)
                            .appSemanticFont(.caption2)
                            .foregroundColor(.red)
                    }
                }

                Toggle(isOn: $settings.preferEmbeddedHEICDepth) {
                    Text("iPhoneポートレートHEICの内蔵深度を優先")
                        .appSemanticFont(.caption)
                }
                .toggleStyle(.checkbox)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )
        }
    }
}

/// DepthStereo 専用：デプス・トーンカーブ（丸み・コントラスト・スケール）＆ 輪郭保護（2層LDI）セクション
struct DepthToneCurveSectionView: View {
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .padding(.vertical, 2)

            HStack {
                Label("デプス・トーンカーブ & 輪郭保護", systemImage: "waveform.path.ecg")
                    .appSemanticFont(.headline, weight: .bold)
                    .foregroundColor(.brightPurple)
                Spacer()
                Button(action: {
                    settings.depthGamma = 1.0
                    settings.depthContrast = 0.0
                    settings.depthScale = 1.0
                    settings.invertDepth = false
                    settings.edgeProtectionMode = 1
                    settings.edgeSoftness = 0.35
                }) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("デプスカーブ設定をリセット")
            }

            // 1. デプス・ガンマ (手前の被写体の丸み・ボリューム感)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("デプス・ガンマ (被写体の丸み)")
                        .appSemanticFont(.subheadline, weight: .bold)
                    Spacer()
                    Text(String(format: "%.2f", settings.depthGamma))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Slider(value: $settings.depthGamma, in: 0.25...2.80, step: 0.05)
                    .tint(.brightPurple)
            }

            // 2. デプス・S字コントラスト (前景と背景の分離度)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("デプス・コントラスト (前後分離)")
                        .appSemanticFont(.subheadline, weight: .bold)
                    Spacer()
                    Text(String(format: "%+.2f", settings.depthContrast))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Slider(value: $settings.depthContrast, in: -0.90...0.90, step: 0.05)
                    .tint(.brightPurple)
            }

            // 3. 奥行きレンジ倍率 (Depth Scale)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("デプス構造レンジ倍率")
                        .appSemanticFont(.subheadline, weight: .bold)
                    Spacer()
                    Text(String(format: "%.2fx", settings.depthScale))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Slider(value: $settings.depthScale, in: 0.20...2.50, step: 0.05)
                    .tint(.brightPurple)
            }

            // 4. 輪郭オクルージョン保護 (Edge Guard)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("輪郭オクルージョン保護")
                        .appSemanticFont(.subheadline, weight: .bold)
                    Spacer()
                    Toggle("", isOn: $settings.enableEdgeProtection)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(.brightPurple)
                        .labelsHidden()
                }

                if settings.enableEdgeProtection {
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("", selection: $settings.edgeProtectionMode) {
                            Text("ソフト連続").tag(0)
                            Text("2層LDI補完").tag(1)
                            Text("境界ブラー").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        if settings.edgeProtectionMode == 1 {
                            // 2層LDI補完時のAI背景インペイント連携トグル
                            Toggle(isOn: $settings.enableAILDIInpainting) {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10))
                                        .foregroundColor(.brightPurple)
                                    Text("LaMa AI背景インペイント2層分離")
                                        .appSemanticFont(.caption, weight: .semibold)
                                }
                            }
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(.brightPurple)
                        }

                        // 5. 境界フェザー・滑らかさ
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("輪郭エッジ保護の滑らかさ")
                                    .appSemanticFont(.caption, weight: .semibold)
                                Spacer()
                                Text(String(format: "%.0f%%", settings.edgeSoftness * 100.0))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Slider(value: $settings.edgeSoftness, in: 0.05...1.00, step: 0.05)
                                .tint(.brightPurple)
                        }
                    }
                } else {
                    Text("保護オフ: 前バージョン（素朴なDIBR探索）で描画中")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }

            Toggle(isOn: $settings.invertDepth) {
                Text("深度の前後を反転 (Invert Depth)")
                    .appSemanticFont(.caption, weight: .semibold)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(.brightPurple)
        }
    }
}
