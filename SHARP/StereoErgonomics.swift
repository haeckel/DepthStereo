import Foundation
import SwiftUI

// MARK: - 立体視幾何学および生体適合性（パーシバルの快適帯域・3DC基準）評価エンジン

/// 『立体視における撮影幾何学、視差設計、および生体適合性の体系的分析』に準拠した
/// 視差角・ジオプター差 (VAC)・生体安全性の評価およびリアルタイム計算を行うモジュール
struct StereoErgonomics {
    
    /// 生体快適性ゾーン区分
    enum SafetyZone: String, CaseIterable {
        case comfortable // 快適帯域（Percival準拠: δ ≤ 0.8°）
        case moderate    // 許容帯域（アクション・短時間鑑賞: 0.8° < δ ≤ 1.2°）
        case excessive   // 過剰視差（視覚疲労・融像困難リスク: δ > 1.2°）
        
        var color: Color {
            switch self {
            case .comfortable: return Color(red: 0.22, green: 0.82, blue: 0.44) // エメラルドグリーン
            case .moderate:    return Color(red: 0.96, green: 0.70, blue: 0.16) // アンバーイエロー
            case .excessive:   return Color(red: 0.94, green: 0.32, blue: 0.28) // コーラルレッド
            }
        }
        
        var localizedKey: String {
            switch self {
            case .comfortable: return "stereo_zone_comfortable"
            case .moderate:    return "stereo_zone_moderate"
            case .excessive:   return "stereo_zone_excessive"
            }
        }
    }
    
    /// ステレオベース（depth: 0.0〜60.0、標準 20.0）から片眼視差角（度数法）を算出
    /// 2.5D DIBR ＆ パーシバル快適帯域キャリブレーション準拠:
    /// スライダー depth = 20 のとき δ ≈ 0.48° (標準瞳孔間距離 64mm 相当・快適な自然立体視)
    /// depth = 35 のとき δ ≈ 0.84° (安全リミッター上限・パーシバル快適帯域境界)
    /// depth = 50 のとき δ ≈ 1.20° (許容限界帯域)
    static func computeDisparityAngle(depth: Double) -> Double {
        if depth <= 0.0 { return 0.0 }
        let angleDeg = max(0.0, depth * 0.024)
        return angleDeg
    }
    
    /// 視差角からジオプター差 ΔD (Vergence-Accommodation Conflict) を算出
    /// 標準視距離 V = 1.2m, 瞳孔間距離 be = 0.065m 想定
    /// ΔD ≈ δ_rad / be ≈ (δ_deg * π / 180) / 0.065 ≈ δ_deg * 0.2687
    static func computeDiopterDelta(disparityAngleDeg: Double) -> Double {
        return disparityAngleDeg * 0.2687
    }
    
    /// 視差角から安全ゾーンを判定
    /// 3Dコンソーシアム推奨（±0.7°〜0.8°以内 = 快適）
    /// 限界帯域（±1.0°〜1.2° = 許容）
    static func evaluateSafetyZone(disparityAngleDeg: Double) -> SafetyZone {
        if disparityAngleDeg <= 0.80 {
            return .comfortable
        } else if disparityAngleDeg <= 1.20 {
            return .moderate
        } else {
            return .excessive
        }
    }
    
    /// 開散（Hyperdivergence）リスクの判定
    /// フォーカスが大きくマイナス（遠景引き込み）に振り切られ、かつステレオベースも大きい場合、
    /// 無限遠視差が瞳孔間距離を超過して視線開散が生じる。
    static func isDivergenceRisk(focus: Double, depth: Double) -> Bool {
        return focus <= -45.0 && depth > 25.0
    }
    
    /// 安全リミッター適用時の最大depth値（視差角約0.84° = 3DC上限・パーシバル快適境界）
    static let safetyLimitMaxDepth: Double = 35.0
    /// ステレオベースの最大設定値（2層LDIおよびDIBRが破綻しない上限）
    static let maxAllowedDepth: Double = 60.0

    /// インテリジェント・オートデプス定数
    /// デフォルト: 飛び出し 0% / 引き込み 100%（眼精疲労ゼロの安全基準）
    /// 最大値: 飛び出し 25% / 引き込み 75%（迫力と快適性の両立限界）
    static let defaultPopOutRatio: Double = 0.0
    static let maxPopOutRatio: Double = 0.25
    static let optimalComfortDepth: Double = 20.0      // パーシバル快適帯域推奨ステレオベース（標準64mm相当）

    // MARK: - 案件4: 物理シネマ・リグ (Cinema Rig) 光学幾何学エンジン
    
    /// 35mmフルサイズ換算焦点距離 [mm] から 垂直視野角 FOV [度] を算出
    /// フルサイズセンサー垂直寸法: 24.0mm
    /// fovy = 2 * arctan(12.0 / focalLength)
    static func fovDegreesFromFocalLength(_ focalLengthMm: Double) -> Double {
        let f = max(5.0, focalLengthMm)
        let rad = 2.0 * atan(12.0 / f)
        return rad * 180.0 / .pi
    }
    
    /// 垂直視野角 FOV [度] から 35mmフルサイズ換算焦点距離 [mm] を逆算
    /// focalLength = 12.0 / tan(fovy_rad / 2)
    static func focalLengthMmFromFovDegrees(_ fovDegrees: Double) -> Double {
        let rad = max(1.0, min(160.0, fovDegrees)) * .pi / 180.0
        let tanHalf = tan(rad * 0.5)
        return 12.0 / max(0.0001, tanHalf)
    }
    
    /// ステレオベース (depth: 0〜60) から 物理基線長 [mm] を換算
    /// depth 20.0 (標準ステレオベース) = 人間の標準瞳孔間距離 64.0mm
    static func interaxialMmFromDepth(_ depth: Double) -> Double {
        return depth * (64.0 / 20.0)
    }
    
    /// 物理基線長 [mm] から ステレオベース (depth) を換算
    static func depthFromInteraxialMm(_ interaxialMm: Double) -> Double {
        return interaxialMm * (20.0 / 64.0)
    }
    
    /// Bercovitz（ベルコヴィッツ）方程式に基づく最適基線長 [mm] の算出
    /// - Parameters:
    ///   - zNear: シーンの最前面被写体距離 [m]
    ///   - zFar: シーンの最遠面被写体距離 [m]
    ///   - focalLengthMm: レンズ焦点距離 [mm] (フルサイズ換算)
    ///   - targetDisparityAngleDeg: 許容視差角 (デフォルト 0.73° = パーシバル快適帯域中央)
    /// - Returns: 推奨基線長 [mm]
    static func calculateBercovitzInteraxial(zNear: Double, zFar: Double, focalLengthMm: Double, targetDisparityAngleDeg: Double = 0.73) -> Double {
        let zn = max(0.2, min(zNear, zFar))
        let zf = max(zn + 0.1, max(zNear, zFar))
        let f = max(10.0, focalLengthMm)
        
        // 許容最大視差角（rad）
        let maxAngleRad = targetDisparityAngleDeg * .pi / 180.0
        
        // センサー面上の許容視差量 P [mm]
        // P ≈ 2 * f * tan(maxAngleRad / 2)
        let pDisparity = 2.0 * f * tan(maxAngleRad * 0.5)
        
        // Bercovitz公式: t = (P * zn * zf) / (f * (zf - zn)) * 1000 (メートルからミリ換算)
        let depthSpan = zf - zn
        if depthSpan <= 0.001 { return 64.0 }
        
        let tMeters = (pDisparity * zn * zf) / (f * depthSpan)
        let tMm = tMeters * 1000.0
        
        // 人間工学的な安全範囲にクランプ (マクロ 5mm 〜 超遠景 250mm)
        return max(5.0, min(250.0, tMm))
    }
    
    /// シーン深度と飛び出し比率に基づく理想のゼロ視差面収束距離 [m]
    static func calculateConvergenceDistance(zNear: Double, zFar: Double, popOutRatio: Double) -> Double {
        let zn = max(0.2, min(zNear, zFar))
        let zf = max(zn + 0.1, max(zNear, zFar))
        let clampedRatio = max(-0.25, min(1.75, popOutRatio))
        return zn + clampedRatio * (zf - zn)
    }
}

// MARK: - 人間工学視差セーフティ・インジケーターUI

struct StereoSafetyIndicatorView: View {
    @ObservedObject var settings: AppSettings
    var onSettingsChanged: () -> Void
    var onOptimizeGoldenRatio: (() -> Void)? = nil
    
    private var disparityAngle: Double {
        StereoErgonomics.computeDisparityAngle(depth: settings.depth)
    }
    
    private var diopterDelta: Double {
        StereoErgonomics.computeDiopterDelta(disparityAngleDeg: disparityAngle)
    }
    
    private var zone: StereoErgonomics.SafetyZone {
        StereoErgonomics.evaluateSafetyZone(disparityAngleDeg: disparityAngle)
    }
    
    private var isDivergent: Bool {
        StereoErgonomics.isDivergenceRisk(focus: settings.focus, depth: settings.depth)
    }
    
    /// 警告表示判定: 過剰視差（赤ゾーン）または極端なフォーカスによる開散リスク時のみ
    private var hasWarning: Bool {
        zone == .excessive || isDivergent
    }
    
    private var warningMessageKey: String {
        isDivergent ? "stereo_divergence_warning" : "stereo_excessive_warning"
    }
    
    init(settings: AppSettings, onSettingsChanged: @escaping () -> Void, onOptimizeGoldenRatio: (() -> Void)? = nil) {
        self.settings = settings
        self.onSettingsChanged = onSettingsChanged
        self.onOptimizeGoldenRatio = onOptimizeGoldenRatio
    }
    
    var body: some View {
        VStack(spacing: 7) {
            // 1行目: 視差角・ジオプター値（大文字・改行なし）と状態バッジ
            HStack(alignment: .center, spacing: 5) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(zone.color)
                
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(format: "±%.2f°", disparityAngle))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(String(format: "(±%.2fD)", diopterDelta))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .minimumScaleFactor(0.85)
                
                Spacer(minLength: 4)
                
                // ゾーン状態バッジ（簡潔な単語＋大きめのフォント）
                HStack(spacing: 3) {
                    Circle()
                        .fill(zone.color)
                        .frame(width: 5, height: 5)
                    Text(LocalizedStringKey(zone.localizedKey))
                        .font(.system(size: 10.5, weight: .bold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(
                    Capsule()
                        .fill(zone.color.opacity(0.18))
                        .overlay(Capsule().stroke(zone.color.opacity(0.6), lineWidth: 0.8))
                )
                .foregroundColor(zone.color)
            }
            .frame(maxWidth: .infinity)
            
            // 2行目: ゾーンメーター（ゲージ）と安全リミッターボタン
            HStack(alignment: .center, spacing: 8) {
                GeometryReader { geo in
                    let totalWidth = geo.size.width
                    let maxMeterAngle: Double = 1.5
                    let progress = min(1.0, max(0.0, disparityAngle / maxMeterAngle))
                    let comfortableEndRatio = 0.8 / maxMeterAngle  // 約 53.3% (depth 0〜33)
                    let moderateEndRatio = 1.2 / maxMeterAngle     // 80.0% (depth 33〜50)
                    
                    ZStack(alignment: .leading) {
                        // 背景トラック（3分割ゾーン）
                        HStack(spacing: 2) {
                            // 快適ゾーン (緑: 0〜0.8°)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(red: 0.22, green: 0.82, blue: 0.44).opacity(0.40))
                                .frame(width: max(2, totalWidth * CGFloat(comfortableEndRatio) - 1.5))
                            
                            // 許容ゾーン (黄: 0.8〜1.2°)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(red: 0.96, green: 0.70, blue: 0.16).opacity(0.40))
                                .frame(width: max(2, totalWidth * CGFloat(moderateEndRatio - comfortableEndRatio) - 1.5))
                            
                            // 過剰ゾーン (赤: 1.2〜2.4°+)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(red: 0.94, green: 0.32, blue: 0.28).opacity(0.40))
                                .frame(width: max(2, totalWidth * CGFloat(1.0 - moderateEndRatio)))
                        }
                        .frame(height: 5)
                        
                        // 現在の視差角インジケーター（カーソルピン）
                        Capsule()
                            .fill(zone.color)
                            .frame(width: 4.5, height: 11)
                            .shadow(color: zone.color.opacity(0.9), radius: 2.5, x: 0, y: 0)
                            .offset(x: min(max(0, totalWidth * CGFloat(progress) - 2.25), totalWidth - 4.5))
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                }
                .frame(height: 14)
                .frame(maxWidth: .infinity)
                
                // 安全リミッター (1.0° 制限) トグルボタン
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        settings.stereoSafetyLimitEnabled.toggle()
                        if settings.stereoSafetyLimitEnabled && settings.depth > StereoErgonomics.safetyLimitMaxDepth {
                            settings.depth = StereoErgonomics.safetyLimitMaxDepth
                            onSettingsChanged()
                        }
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: settings.stereoSafetyLimitEnabled ? "shield.fill" : "shield")
                            .font(.system(size: 10, weight: .bold))
                        Text(settings.stereoSafetyLimitEnabled ? "Safe" : "Limit")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(settings.stereoSafetyLimitEnabled ? Color.green.opacity(0.2) : Color.secondary.opacity(0.14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(settings.stereoSafetyLimitEnabled ? Color.green.opacity(0.7) : Color.secondary.opacity(0.35), lineWidth: 0.8)
                            )
                    )
                    .foregroundColor(settings.stereoSafetyLimitEnabled ? .green : .primary)
                }
                .buttonStyle(.plain)
                .help(String(localized: "stereo_safety_limit_help"))
            }
            
            // 3行目: 過剰視差・開散警告バナー（赤ゾーンまたは開散時のみ表示）
            if hasWarning {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(LocalizedStringKey(warningMessageKey))
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 2)
                    
                    if let onOptimizeGoldenRatio {
                        Button(action: {
                            onOptimizeGoldenRatio()
                        }) {
                            HStack(spacing: 2) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("✨最適化")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.red.opacity(0.85))
                            )
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "stereo_golden_ratio_auto_help"))
                    }
                }
                .foregroundColor(.red)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.red.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.red.opacity(0.45), lineWidth: 0.8))
                )
                .help(String(localized: "stereo_warning_help"))
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
        )
    }
}

// MARK: - 案件4: 物理シネマ・リグ (Cinema Rig) コントロールUI

struct StereoCinemaRigControlView: View {
    @ObservedObject var settings: AppSettings
    @Binding var isExpanded: Bool
    var onSettingsChanged: () -> Void

    /// 外側ステレオベース (depth) に完全連動した物理基線長 [mm]
    private var interaxialMm: Double {
        StereoErgonomics.interaxialMmFromDepth(settings.depth)
    }

    /// 外側視野角 (fov / ズーム) に完全連動した35mm換算焦点距離 [mm]
    private var focalLengthMm: Double {
        StereoErgonomics.focalLengthMmFromFovDegrees(settings.fov)
    }

    /// 基線長のカテゴリー区分
    private var interaxialCategoryTag: String {
        if interaxialMm < 25.0 {
            return "マクロ"
        } else if interaxialMm <= 55.0 {
            return "狭基線"
        } else if interaxialMm <= 75.0 {
            return "標準 (瞳孔)"
        } else if interaxialMm <= 130.0 {
            return "広基線"
        } else {
            return "遠景"
        }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                // A. 物理ベース・オフアキシス投影トグル
                // 過去のプロジェクトとの完全な後方互換性を保つため、従来モード(OFF)と物理オフアキシス投影(ON)を切り替え可能
                Toggle(isOn: $settings.isCinemaRigMode) {
                    HStack(spacing: 5) {
                        Image(systemName: "video.badge.waveform")
                            .foregroundColor(.brightPurple)
                        Text("stereo_cinema_rig_enable")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.primary)
                    }
                }
                .toggleStyle(.switch)
                .tint(.brightPurple)
                .onChange(of: settings.isCinemaRigMode) { _, _ in
                    onSettingsChanged()
                }
                .help(String(localized: "stereo_cinema_rig_enable_help"))
                
                // B. 光学テレメトリー情報カード（数値表示のみ・HUD風モニター）
                VStack(spacing: 6) {
                    // 1. 基線長 (Interaxial)
                    HStack {
                        Text("stereo_rig_interaxial")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.secondary)
                            .help(String(localized: "stereo_rig_interaxial_help"))
                        Spacer()
                        HStack(spacing: 4) {
                            Text(String(format: "%.1f mm", interaxialMm))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.primary)
                            Text(interaxialCategoryTag)
                                .font(.system(size: 8.5, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(
                                        (interaxialMm >= 55.0 && interaxialMm <= 75.0)
                                            ? Color.brightPurple.opacity(0.18)
                                            : Color.primary.opacity(0.08)
                                    )
                                )
                                .foregroundColor(
                                    (interaxialMm >= 55.0 && interaxialMm <= 75.0)
                                        ? Color.brightPurple
                                        : Color.secondary
                                )
                        }
                    }
                    
                    Divider().opacity(0.4)
                    
                    // 2. ゼロ視差面距離 (Convergence Distance / ZPP)
                    HStack {
                        Text("stereo_rig_convergence")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.secondary)
                            .help(String(localized: "stereo_rig_convergence_help"))
                        Spacer()
                        Text(String(format: "%.2f m", max(0.1, settings.rigConvergenceDistance)))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.primary)
                    }
                    
                    Divider().opacity(0.4)
                    
                    // 3. 換算焦点距離 (Lens / 35mm Equiv)
                    HStack {
                        Text("stereo_rig_lens")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.secondary)
                            .help(String(localized: "stereo_rig_lens_help"))
                        Spacer()
                        Text(String(format: "%d mm", Int(round(focalLengthMm))))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.primary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
                        )
                )
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "film")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.brightPurple)
                Text("stereo_cinema_rig_title")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                if settings.isCinemaRigMode {
                    Text("ON")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.brightPurple))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
        )
    }
}

/// 動的フローティング・ウィンドウ (DFW) コントロールビュー
/// 飛び出し視差によるフレーム破壊（Window Violation）および網膜闘争を防ぐ
struct StereoFloatingWindowControlView: View {
    @ObservedObject var settings: AppSettings
    var onSettingsChanged: (() -> Void)? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("stereo_dfw_title", systemImage: "macwindow.on.rectangle")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity)
            
            // モード切り替え (Off / Auto / Fixed)
            Picker("", selection: $settings.dfwMode) {
                Text("stereo_dfw_off").tag(0)
                Text("stereo_dfw_auto").tag(1)
                Text("stereo_dfw_fixed").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: settings.dfwMode) { _, _ in
                onSettingsChanged?()
            }
            
            if settings.dfwMode != 0 {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("stereo_dfw_width")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary)
                        Spacer()
                        ResetButton(isModified: abs(settings.dfwAmount - 0.03) > 0.001) {
                            settings.dfwAmount = 0.03
                            onSettingsChanged?()
                        }
                        NumericInput(
                            value: Binding(
                                get: { settings.dfwAmount * 100.0 },
                                set: { newValue in
                                    settings.dfwAmount = min(8.0, max(1.0, newValue)) / 100.0
                                    onSettingsChanged?()
                                }
                            ),
                            range: 1.0...8.0,
                            format: "%.1f"
                        ) {
                            onSettingsChanged?()
                        }
                        Text("%")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.brightPurple)
                    }
                    Slider(value: $settings.dfwAmount, in: 0.01...0.08, step: 0.005)
                        .tint(.brightPurple)
                        .onChange(of: settings.dfwAmount) { _, _ in
                            onSettingsChanged?()
                        }
                }
                .padding(.top, 2)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
        )
        .help(String(localized: "stereo_dfw_help"))
    }
}
