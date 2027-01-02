import SwiftUI
import AppKit
import StereoStudioCore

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
                    Text(depthRunner.isRestoredFromProject
                         ? String(format: "保存済 · %.0f ms", depthRunner.lastInferenceTimeMs)
                         : String(format: "%.0f ms", depthRunner.lastInferenceTimeMs))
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

            // 2. AI深度エンジン切替 (MoGe-2 / Depth Anything 3 & V2 / Apple Depth Pro)
            let selectedEngine = DepthAnythingRunner.DepthEngine(rawValue: settings.depthModelEngine) ?? .depthPro
            let isSelectedInstalled = DepthAnythingRunner.isModelInstalled(for: selectedEngine)
            let isAnyInstalled = DepthAnythingRunner.isAnyCoreMLModelInstalled

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("深度エンジン")
                        .appSemanticFont(.caption, weight: .semibold)
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("深度エンジン", selection: $settings.depthModelEngine) {
                        Section(header: Text("提案A：幾何学・法線重視 (MIT 商用クリーン)")) {
                            Text(DepthAnythingRunner.DepthEngine.moge2ViTB.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.moge2ViTB.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.moge2ViTL.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.moge2ViTL.rawValue)
                        }
                        Section(header: Text("提案B：汎用単眼深度 (Depth Anything 世代)")) {
                            Text(DepthAnythingRunner.DepthEngine.depthAnythingV3Mono.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthAnythingV3Mono.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.depthAnythingV2Large.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthAnythingV2Large.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.depthAnythingV2Small.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthAnythingV2Small.rawValue)
                        }
                        Section(header: Text("次世代 Depth Pro 2 (動画一貫性+メトリック深度)")) {
                            Text(DepthAnythingRunner.DepthEngine.depthPro2Small.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthPro2Small.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.depthPro2Base.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthPro2Base.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.depthPro2Large.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthPro2Large.rawValue)
                            Text(DepthAnythingRunner.DepthEngine.depthPro2Huge.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthPro2Huge.rawValue)
                        }
                        Section(header: Text("超高精細メトリック深度 (1536px)")) {
                            Text(DepthAnythingRunner.DepthEngine.depthPro.shortLabel)
                                .tag(DepthAnythingRunner.DepthEngine.depthPro.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .controlSize(.small)
                    .onChange(of: settings.depthModelEngine) { _ in
                        onReloadDepthRequested?()
                    }
                }

                Text(selectedEngine.badgeSummary)
                    .appSemanticFont(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(2)

                if selectedEngine.isDepthPro2Engine {
                    Toggle(NSLocalizedString("depth_pro2_highres_720p_toggle", comment: ""), isOn: $settings.depthPro2HighRes720p)
                        .toggleStyle(.checkbox)
                        .appSemanticFont(.caption2)
                        .onChange(of: settings.depthPro2HighRes720p) { _ in
                            onReloadDepthRequested?()
                        }
                }
            }

            // 3. 現在の深度エンジン状態 & Core ML モデル導入カード
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(depthRunner.lastSourceType.isWAFTStereo
                              ? Color.cyan
                              : (depthRunner.isRestoredFromProject
                                 ? Color.brightTeal
                                 : (isSelectedInstalled
                                    ? (selectedEngine == .depthPro ? Color.blue : Color.green)
                                    : (isAnyInstalled ? Color.yellow : Color.orange))))
                        .frame(width: 7, height: 7)
                    Text(depthRunner.isRestoredFromProject
                         ? (depthRunner.lastSourceType.isWAFTStereo
                            ? String(format: NSLocalizedString("depth_source_waft_format", comment: ""), depthRunner.lastSourceType.rawValue)
                            : "プロジェクト保存済みデプス復元 (\(depthRunner.lastSourceType.rawValue))")
                         : (isSelectedInstalled
                            ? "\(selectedEngine.shortLabel) 稼働中"
                            : (isAnyInstalled
                               ? "\(selectedEngine.shortLabel) 未導入 (導入済みモデルへフォールバック)"
                               : "Vision ネイティブ深度 (Core ML未導入)")))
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

                if !isSelectedInstalled {
                    if downloader.isDownloading {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: downloader.progress)
                                .tint(.brightBlue)
                            Text(downloader.statusMessage)
                                .appSemanticFont(.caption2)
                                .foregroundColor(.secondary)
                        }
                    } else if !selectedEngine.huggingFaceRepoId.isEmpty {
                        Button(action: {
                            downloader.downloadModel(for: selectedEngine) { _ in
                                onReloadDepthRequested?()
                            }
                        }) {
                            HStack {
                                Image(systemName: "arrow.down.circle.fill")
                                Text("\(selectedEngine.shortLabel) をダウンロード")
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

/// デプス・トーンカーブ（丸み・コントラスト・スケール）＆ 輪郭保護（2層LDI）セクション
struct DepthToneCurveSectionView: View {
    @ObservedObject var settings = AppSettings.shared
    var accentColor: Color = .brightAmber
    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .padding(.vertical, 2)

            let isAnyModified = abs(settings.depthGamma - 1.0) > 0.01 ||
                                abs(settings.depthContrast) > 0.01 ||
                                abs(settings.depthScale - 1.0) > 0.01 ||
                                settings.invertDepth != false ||
                                settings.enableEdgeProtection != false ||
                                settings.edgeProtectionMode != 1 ||
                                abs(settings.edgeSoftness - 0.35) > 0.01

            HStack(spacing: 6) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(accentColor)
                            .frame(width: 12)
                        Label("デプス・トーンカーブ & 輪郭保護", systemImage: "waveform.path.ecg")
                            .appSemanticFont(.headline, weight: .bold)
                            .foregroundColor(accentColor)
                        if !isExpanded && isAnyModified {
                            Circle()
                                .fill(accentColor)
                                .frame(width: 6, height: 6)
                                .help("初期値から変更されています")
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ResetButton(isModified: isAnyModified) {
                    settings.depthGamma = 1.0
                    settings.depthContrast = 0.0
                    settings.depthScale = 1.0
                    settings.invertDepth = false
                    settings.enableEdgeProtection = false
                    settings.edgeProtectionMode = 1
                    settings.edgeSoftness = 0.35
                }
                .help("デプスカーブ設定を初期値にリセット")
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    // 1. デプス・ガンマ (手前の被写体の丸み・ボリューム感)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("デプス・ガンマ (被写体の丸み)")
                                .appSemanticFont(.subheadline, weight: .bold)
                                .foregroundColor(.primary)
                            Spacer()
                            ResetButton(isModified: abs(settings.depthGamma - 1.0) > 0.01) {
                                settings.depthGamma = 1.0
                            }
                            NumericInput(value: $settings.depthGamma, range: 0.50...2.00, format: "%.2f")
                        }
                        Slider(value: $settings.depthGamma, in: 0.50...2.00, step: 0.05)
                            .tint(accentColor)
                    }

                    // 2. デプス・S字コントラスト (前景と背景の分離度)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("デプス・コントラスト (前後分離)")
                                .appSemanticFont(.subheadline, weight: .bold)
                                .foregroundColor(.primary)
                            Spacer()
                            ResetButton(isModified: abs(settings.depthContrast) > 0.01) {
                                settings.depthContrast = 0.0
                            }
                            NumericInput(value: $settings.depthContrast, range: -0.50...0.50, format: "%.2f")
                        }
                        Slider(value: $settings.depthContrast, in: -0.50...0.50, step: 0.05)
                            .tint(accentColor)
                    }

                    // 3. 奥行きレンジ倍率 (Depth Scale)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("デプス構造レンジ倍率")
                                .appSemanticFont(.subheadline, weight: .bold)
                                .foregroundColor(.primary)
                            Spacer()
                            ResetButton(isModified: abs(settings.depthScale - 1.0) > 0.01) {
                                settings.depthScale = 1.0
                            }
                            NumericInput(value: $settings.depthScale, range: 0.50...1.50, format: "%.2f")
                            Text("x")
                                .appSemanticFont(.subheadline, weight: .bold)
                                .foregroundColor(accentColor)
                        }
                        Slider(value: $settings.depthScale, in: 0.50...1.50, step: 0.05)
                            .tint(accentColor)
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
                                .tint(accentColor)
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
                                                .foregroundColor(accentColor)
                                            Text("LaMa AI背景インペイント2層分離")
                                                .appSemanticFont(.caption, weight: .semibold)
                                        }
                                    }
                                    .toggleStyle(.switch)
                                    .controlSize(.mini)
                                    .tint(accentColor)
                                }

                                // 5. 境界フェザー・滑らかさ
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("輪郭エッジ保護の滑らかさ")
                                            .appSemanticFont(.caption, weight: .semibold)
                                            .foregroundColor(.primary)
                                        Spacer()
                                        ResetButton(isModified: abs(settings.edgeSoftness - 0.35) > 0.01) {
                                            settings.edgeSoftness = 0.35
                                        }
                                        NumericInput(
                                            value: Binding(
                                                get: { (settings.edgeSoftness * 100.0).rounded() },
                                                set: { settings.edgeSoftness = min(100.0, max(5.0, $0)) / 100.0 }
                                            ),
                                            range: 5.0...100.0,
                                            format: "%.0f"
                                        )
                                        Text("%")
                                            .appSemanticFont(.caption, weight: .bold)
                                            .foregroundColor(accentColor)
                                    }
                                    Slider(value: $settings.edgeSoftness, in: 0.05...1.00, step: 0.05)
                                        .tint(accentColor)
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
                    .tint(accentColor)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
