import Foundation
import SwiftUI

class AppSettings: ObservableObject {
    @AppStorage("modelPath") var modelPath: String = ""
    
    @Published var stereoMode: Int = UserDefaults.standard.object(forKey: "stereoMode") as? Int ?? 4 {
        didSet {
            UserDefaults.standard.set(stereoMode, forKey: "stereoMode")
            if stereoMode != 0 && stereoMode != 1 && stereoMode != 5 {
                isSwapped = false
            }
        }
    }
    @Published var isSwapped: Bool = UserDefaults.standard.bool(forKey: "isSwapped") {
        didSet { UserDefaults.standard.set(isSwapped, forKey: "isSwapped") }
    }
    @AppStorage("isHalfSBS") var isHalfSBS: Bool = false
    @Published var displayMode: Int = UserDefaults.standard.object(forKey: "displayMode") as? Int ?? 7 {
        didSet { UserDefaults.standard.set(displayMode, forKey: "displayMode") }
    }
    @Published var isShowingTimeline: Bool = UserDefaults.standard.object(forKey: "isShowingTimeline") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isShowingTimeline, forKey: "isShowingTimeline") }
    }
    @Published var isShowingInspector: Bool = UserDefaults.standard.object(forKey: "isShowingInspector") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isShowingInspector, forKey: "isShowingInspector") }
    }
    
    @AppStorage("focus") var focus: Double = 0.0
    @AppStorage("depth") var depth: Double = 20.0
    @AppStorage("roll") var roll: Double = 0.0
    @AppStorage("backgroundColor") var backgroundColor: String = "#000000FF"
    @AppStorage("backgroundColorBottom") var backgroundColorBottom: String = "#333333FF"
    @AppStorage("bgMode") var bgMode: Int = 0 // 0: Solid, 1: Gradient
    @AppStorage("fov") var fov: Double = 35.0
    @AppStorage("zoomSensitivity") var zoomSensitivity: Double = 0.5
    @AppStorage("invertScrollZoom") var invertScrollZoom: Bool = false
    @AppStorage("modelOffset") var modelOffset: Double = 0.0
    @AppStorage("modelOffsetX") var modelOffsetX: Double = 0.0
    @AppStorage("modelOffsetY") var modelOffsetY: Double = 0.0
    @AppStorage("modelScale") var modelScale: Double = 1.0
    @AppStorage("blackPoint") var blackPoint: Double = 0.0
    @AppStorage("showFPS") var showFPS: Bool = false
    @AppStorage("previewResolutionScale") var previewResolutionScale: Double = 1.0
    @AppStorage("lightingEnabled") var lightingEnabled: Bool = false
    @AppStorage("lightAzimuth") var lightAzimuth: Double = 45.0
    @AppStorage("lightElevation") var lightElevation: Double = 50.0
    @AppStorage("lightIntensity") var lightIntensity: Double = 2.10
    @AppStorage("ambientIntensity") var ambientIntensity: Double = 2.20
    @AppStorage("shadowContrast") var shadowContrast: Double = 2.0
    @AppStorage("restoreBlackPointEnabled") var restoreBlackPointEnabled: Bool = false
    @Published var restoreBlackPoint: Double = 0.0
    @Published var brightness: Double = 0.0
    @Published var contrast: Double = 0.0

    @AppStorage("stereoBorderSize") var stereoBorderSize: Double = 5.0
    @AppStorage("stereoBorderColor") var stereoBorderColor: String = "#000000FF"
    /// 人間工学・パーシバル快適帯域（視差角最大約1.0°）に制限する安全リミッター
    @AppStorage("stereoSafetyLimitEnabled") var stereoSafetyLimitEnabled: Bool = false
    /// 動的フローティング・ウィンドウ (DFW: Dynamic Floating Window) モード
    /// 0: オフ, 1: 自動/動的 (飛び出し連動), 2: 常時固定
    @AppStorage("dfwMode") var dfwMode: Int = 0
    /// DFWの側端マスク幅比率 (0.01 ~ 0.08、標準 0.03 = 3%)
    @AppStorage("dfwAmount") var dfwAmount: Double = 0.03
    /// 飛び出し比率 (前駆空間比率: 0.0 ~ 0.25 = 0%〜25%、デフォルト 0.0 = 0%)
    /// 0%手前・100%奥をデフォルトとし、最大25%手前・75%奥まで任意設定可能
    @AppStorage("stereoPopOutRatio") var stereoPopOutRatio: Double = 0.0
    
    // MARK: - 案件4: 物理シネマ・リグ (Cinema Rig Mode) 設定
    /// 物理シネマ・リグモード（実寸mm/mベースのピュア平行光軸オフアキシス投影）の有効化
    @AppStorage("isCinemaRigMode") var isCinemaRigMode: Bool = false
    /// 基線長 (Interaxial Distance): mm単位 (デフォルト 64.0 mm = 人間の平均瞳孔間距離)
    @AppStorage("rigInteraxial") var rigInteraxial: Double = 64.0
    /// ゼロ視差面距離 (Convergence Distance / ZPP): メートル単位 (デフォルト 2.0 m)
    @AppStorage("rigConvergenceDistance") var rigConvergenceDistance: Double = 2.0
    /// 35mm換算焦点距離 (Focal Length): mm単位 (デフォルト 35.0 mm)
    @AppStorage("rigFocalLength") var rigFocalLength: Double = 35.0
    
    @AppStorage("customAspectWidth") var customAspectWidth: Double = 16.0
    @AppStorage("customAspectHeight") var customAspectHeight: Double = 9.0
    /// 読み込んだ元画像（オリジナル）の幅・高さ
    @AppStorage("originalImageWidth") var originalImageWidth: Double = 0.0
    @AppStorage("originalImageHeight") var originalImageHeight: Double = 0.0
    /// アスペクト比の表示フィット方式 (0: フィット / Fit / 余白あり, 1: フィル / Fill / 切り抜き)
    @Published var aspectFillMode: Int = UserDefaults.standard.object(forKey: "aspectFillMode") as? Int ?? 1 {
        didSet { UserDefaults.standard.set(aspectFillMode, forKey: "aspectFillMode") }
    }

    /// 各表示モードにおける基準アスペクト比を計算
    func baseAspectRatio(for mode: Int) -> Double {
        switch mode {
        case 1: return 16.0 / 9.0
        case 2: return 4.0 / 3.0
        case 3: return 1.0
        case 4: return 5.0 / 6.0
        case 6: return 9.0 / 16.0
        case 5:
            let w = max(0.1, customAspectWidth)
            let h = max(0.1, customAspectHeight)
            return w / h
        case 7:
            if originalImageWidth > 0 && originalImageHeight > 0 {
                return originalImageWidth / originalImageHeight
            }
            return 16.0 / 9.0
        default: return 16.0 / 9.0
        }
    }
    
    // Rendering Engine: Metal Native only (WebGL deprecated)
    var useMetalRenderer: Bool { true }
    
    // MARK: - DepthStereo (Depth Anything V2/V3, MoGe-2 & Apple Depth Pro Settings)
    /// 深度モデルエンジン:
    /// 0 = Depth Anything V2 Small (518px), 1 = Apple Depth Pro (1536px),
    /// 2 = Depth Anything 3 Mono-Large (504px), 3 = Depth Anything V2 Large (518px),
    /// 4 = MoGe-2 ViT-B Normal (504px), 5 = MoGe-2 ViT-L Normal (1104px)
    @AppStorage("depthModelEngine") var depthModelEngine: Int = 1
    @AppStorage("depthAnythingModelPath") var depthAnythingModelPath: String = ""
    @AppStorage("depthGamma") var depthGamma: Double = 1.0
    @AppStorage("depthContrast") var depthContrast: Double = 0.0
    @AppStorage("depthScale") var depthScale: Double = 1.0
    @AppStorage("invertDepth") var invertDepth: Bool = false
    /// 輪郭オクルージョン保護の有効/無効 (ON/OFF)
    @AppStorage("enableEdgeProtection") var enableEdgeProtection: Bool = false
    /// エッジ保護モード (0: ソフト連続メッシュ, 1: 2層LDIエッジ分離補完, 2: エッジブラー保護)
    @AppStorage("edgeProtectionMode") var edgeProtectionMode: Int = 1
    /// AI背景インペイント2層分離 (LaMa LDI) の有効/無効 (ON/OFF)
    @AppStorage("enableAILDIInpainting") var enableAILDIInpainting: Bool = false
    /// エッジの滑らかさ (0.0 ~ 1.0)
    @AppStorage("edgeSoftness") var edgeSoftness: Double = 0.35
    /// デプス可視化モード (0: 通常RGB, 1: Turboカラーマップ, 2: グレースケール視差)
    @Published var depthVisualizationMode: Int = 0
    /// HEIC内蔵ポートレートDisparityがある場合は優先使用する
    @AppStorage("preferEmbeddedHEICDepth") var preferEmbeddedHEICDepth: Bool = true
    
    // Outpainting Settings (デフォルトは常にOFF)
    @Published var outpaintMode: Int = 0 // 0: Off, 1: Generative AI (CoreML SD 1.5)
    @AppStorage("outpaintDirection") var outpaintDirection: Int = 0 // 0: Both (全体), 1: Horizontal (横のみ), 2: Vertical (縦のみ), 3: Top (上のみ), 4: Bottom (下のみ), 5: Left (左のみ), 6: Right (右のみ)
    @AppStorage("outpaintAspectTarget") var outpaintAspectTarget: Int = 0 // 0: 元比率, 1: 16:9, 2: 4:3, 3: 1:1, 4: 5:6, 5: 数値入力, 6: 9:16
    @AppStorage("outpaintCustomWidth") var outpaintCustomWidth: Double = 16.0
    @AppStorage("outpaintCustomHeight") var outpaintCustomHeight: Double = 9.0
    @AppStorage("outpaintMargin") var outpaintMargin: Double = 0.15 // 0.00 ~ 0.30
    @AppStorage("sdInpaintModelPath") var sdInpaintModelPath: String = ""
    @AppStorage("lamaModelPath") var lamaModelPath: String = ""
    @AppStorage("embeddingGemmaModelPath") var embeddingGemmaModelPath: String = ""
    @AppStorage("outpaintColorizeMonochrome") var outpaintColorizeMonochrome: Bool = true
    /// true: AI処理完了後にAIモデルを解放してメモリを返却（メモリ優先・デフォルト）
    /// false: AIモデルを常駐させ、連続処理を高速化（速度優先）
    @Published var releaseAIModelsAfterGeneration: Bool = UserDefaults.standard.object(forKey: "releaseAIModelsAfterGeneration") as? Bool ?? true {
        didSet { UserDefaults.standard.set(releaseAIModelsAfterGeneration, forKey: "releaseAIModelsAfterGeneration") }
    }
    
    @Published var useLargeTextMode: Bool = UserDefaults.standard.bool(forKey: "useLargeTextMode") {
        didSet { UserDefaults.standard.set(useLargeTextMode, forKey: "useLargeTextMode") }
    }
    
    @Published var isModelLoaded: Bool = false
    @Published var isModelFileMissing: Bool = false
    @Published var isModelLoading: Bool = false
    @Published var currentProjectPath: String? = nil
    @Published var isDirty: Bool = false
    @Published var hasBookmarks: Bool = false
    @Published var isPreviewing: Bool = false
    @Published var isExportingVideo: Bool = false
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    
    func updateUndoRedoState(from um: UndoManager?) {
        let u = um?.canUndo ?? false
        let r = um?.canRedo ?? false
        if self.canUndo != u { self.canUndo = u }
        if self.canRedo != r { self.canRedo = r }
    }
    
    var currentProjectURL: URL? {
        guard let path = currentProjectPath else { return nil }
        return URL(fileURLWithPath: path)
    }
    
    var isSharpMode: Bool {
        displayMode == 0
    }
    
    var isAIModelInstalled: Bool {
        DepthAnythingRunner.isAnyCoreMLModelInstalled
    }
    
    var isSDInpaintModelInstalled: Bool {
        CoreMLSDInpaintRunner.isModelAvailable(customPath: sdInpaintModelPath.isEmpty ? nil : sdInpaintModelPath)
    }
    
    var isDDColorModelInstalled: Bool {
        FileManager.default.fileExists(atPath: DDColorRunner.compiledURL.path) ||
        FileManager.default.fileExists(atPath: DDColorRunner.packageURL.path)
    }
    
    var isLaMaModelInstalled: Bool {
        let customPath = lamaModelPath
        if !customPath.isEmpty && FileManager.default.fileExists(atPath: customPath) {
            return true
        }
        let defaultURL = OutpaintRunner.shared.defaultLaMaPackageURL
        let weightPath = defaultURL.appendingPathComponent("Data/com.apple.CoreML/weights/weight.bin").path
        return FileManager.default.fileExists(atPath: weightPath)
    }

    var isDepthAnythingModelInstalled: Bool {
        DepthAnythingRunner.isDefaultModelInstalled
    }
    
    init() {
        // Reset lighting defaults once for migration to the balanced defaults (v8)
        if !UserDefaults.standard.bool(forKey: "didMigrateLightingBalancedDefaults_v8") {
            self.lightIntensity = 2.10
            self.ambientIntensity = 2.20
            UserDefaults.standard.set(true, forKey: "didMigrateLightingBalancedDefaults_v8")
        }

        // Ensure releaseAIModelsAfterGeneration is true by default
        if UserDefaults.standard.object(forKey: "releaseAIModelsAfterGeneration") == nil {
            self.releaseAIModelsAfterGeneration = true
            UserDefaults.standard.set(true, forKey: "releaseAIModelsAfterGeneration")
        }
    }
    
    static let shared = AppSettings()
    
    var modelURL: URL? {
        guard !modelPath.isEmpty else { return nil }
        return URL(fileURLWithPath: modelPath)
    }
}

extension Font {
    static func appSystem(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let isLarge = AppSettings.shared.useLargeTextMode
        let scale: CGFloat = isLarge ? 1.2 : 1.0
        return .system(size: size * scale, weight: weight, design: design)
    }
    
    static func appSemantic(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let isLarge = AppSettings.shared.useLargeTextMode
        let scale: CGFloat = isLarge ? 1.2 : 1.0
        
        let baseSize: CGFloat
        switch style {
        case .largeTitle: baseSize = 26
        case .title: baseSize = 22
        case .title2: baseSize = 19
        case .title3: baseSize = 17
        case .headline: baseSize = 15
        case .body: baseSize = 13
        case .callout: baseSize = 12
        case .subheadline: baseSize = 11
        case .footnote: baseSize = 10
        case .caption: baseSize = 9
        case .caption2: baseSize = 8
        @unknown default: baseSize = 13
        }
        
        return .system(size: baseSize * scale, weight: weight)
    }
}

struct AppSemanticFontModifier: ViewModifier {
    @ObservedObject var settings = AppSettings.shared
    let style: Font.TextStyle
    let weight: Font.Weight
    
    func body(content: Content) -> some View {
        let isLarge = settings.useLargeTextMode
        let scale: CGFloat = isLarge ? 1.2 : 1.0
        
        let baseSize: CGFloat
        switch style {
        case .largeTitle: baseSize = 26
        case .title: baseSize = 22
        case .title2: baseSize = 19
        case .title3: baseSize = 17
        case .headline: baseSize = 15
        case .body: baseSize = 13
        case .callout: baseSize = 12
        case .subheadline: baseSize = 11
        case .footnote: baseSize = 10
        case .caption: baseSize = 9
        case .caption2: baseSize = 8
        @unknown default: baseSize = 13
        }
        
        return content.font(.system(size: baseSize * scale, weight: weight))
    }
}

struct AppSystemFontModifier: ViewModifier {
    @ObservedObject var settings = AppSettings.shared
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    
    func body(content: Content) -> some View {
        let isLarge = settings.useLargeTextMode
        let scale: CGFloat = isLarge ? 1.2 : 1.0
        return content.font(.system(size: size * scale, weight: weight, design: design))
    }
}

extension View {
    func appSemanticFont(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> some View {
        self.modifier(AppSemanticFontModifier(style: style, weight: weight))
    }
    
    func appSystemFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        self.modifier(AppSystemFontModifier(size: size, weight: weight, design: design))
    }
}
