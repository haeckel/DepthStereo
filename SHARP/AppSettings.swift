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
    @Published var displayMode: Int = UserDefaults.standard.integer(forKey: "displayMode") {
        didSet { UserDefaults.standard.set(displayMode, forKey: "displayMode") }
    }
    @Published var isShowingTimeline: Bool = UserDefaults.standard.object(forKey: "isShowingTimeline") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isShowingTimeline, forKey: "isShowingTimeline") }
    }
    @Published var isShowingInspector: Bool = UserDefaults.standard.object(forKey: "isShowingInspector") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isShowingInspector, forKey: "isShowingInspector") }
    }
    
    @AppStorage("focus") var focus: Double = 0.0
    @AppStorage("depth") var depth: Double = 12.0
    @AppStorage("roll") var roll: Double = 0.0
    @AppStorage("backgroundColor") var backgroundColor: String = "#000000FF"
    @AppStorage("backgroundColorBottom") var backgroundColorBottom: String = "#333333FF"
    @AppStorage("bgMode") var bgMode: Int = 0 // 0: Solid, 1: Gradient
    @AppStorage("fov") var fov: Double = 35.0
    @AppStorage("zoomSensitivity") var zoomSensitivity: Double = 0.5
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

    @AppStorage("stereoBorderSize") var stereoBorderSize: Double = 2.0
    @AppStorage("stereoBorderColor") var stereoBorderColor: String = "#000000FF"
    
    @AppStorage("customAspectWidth") var customAspectWidth: Double = 16.0
    @AppStorage("customAspectHeight") var customAspectHeight: Double = 9.0
    
    // Rendering Engine: false = WebGL (Standard), true = Metal (High-Fidelity Native, Default)
    @AppStorage("useMetalRenderer") var useMetalRenderer: Bool = true
    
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
    /// true: 3DGS生成完了後にAIモデルを解放してメモリを返却（メモリ優先・デフォルト）
    /// false: AIモデルを常駐させ、連続生成を高速化（速度優先）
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
    @Published var isGenerating3DGS: Bool = false
    @Published var isBatchProcessing: Bool = false
    
    var currentProjectURL: URL? {
        guard let path = currentProjectPath else { return nil }
        return URL(fileURLWithPath: path)
    }
    
    var isSharpMode: Bool {
        displayMode == 0
    }
    
    var isAIModelInstalled: Bool {
        guard !modelPath.isEmpty else { return false }
        let ext = URL(fileURLWithPath: modelPath).pathExtension.lowercased()
        let validExtensions = ["mlpackage", "mlmodel", "mlmodelc"]
        return validExtensions.contains(ext) && FileManager.default.fileExists(atPath: modelPath)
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
    
    init() {
        // Set useMetalRenderer to true by default
        if !UserDefaults.standard.bool(forKey: "didMigrateMetalRendererDefaultTrue_v2") {
            self.useMetalRenderer = true
            UserDefaults.standard.set(true, forKey: "useMetalRenderer")
            UserDefaults.standard.set(true, forKey: "didMigrateMetalRendererDefaultTrue_v2")
        }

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
