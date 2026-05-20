import Foundation
import SwiftUI

class AppSettings: ObservableObject {
    @AppStorage("modelPath") var modelPath: String = ""
    
    @Published var stereoMode: Int = UserDefaults.standard.integer(forKey: "stereoMode") {
        didSet { UserDefaults.standard.set(stereoMode, forKey: "stereoMode") }
    }
    @Published var isSwapped: Bool = UserDefaults.standard.bool(forKey: "isSwapped") {
        didSet { UserDefaults.standard.set(isSwapped, forKey: "isSwapped") }
    }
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
    @AppStorage("depth") var depth: Double = 30.0
    @AppStorage("roll") var roll: Double = 0.0
    @AppStorage("backgroundColor") var backgroundColor: String = "#000000FF"
    @AppStorage("backgroundColorBottom") var backgroundColorBottom: String = "#333333FF"
    @AppStorage("bgMode") var bgMode: Int = 0 // 0: Solid, 1: Gradient
    @AppStorage("fov") var fov: Double = 45.0
    @AppStorage("zoomSensitivity") var zoomSensitivity: Double = 0.5
    @AppStorage("modelOffset") var modelOffset: Double = 0.0
    @AppStorage("modelOffsetX") var modelOffsetX: Double = 0.0
    @AppStorage("modelOffsetY") var modelOffsetY: Double = 0.0
    @AppStorage("blackPoint") var blackPoint: Double = 0.0
    @AppStorage("showFPS") var showFPS: Bool = false
    @AppStorage("previewResolutionScale") var previewResolutionScale: Double = 1.0
    @AppStorage("lightingEnabled") var lightingEnabled: Bool = true
    @AppStorage("lightAzimuth") var lightAzimuth: Double = 45.0
    @AppStorage("lightElevation") var lightElevation: Double = 50.0
    @AppStorage("lightIntensity") var lightIntensity: Double = 1.0
    @AppStorage("ambientIntensity") var ambientIntensity: Double = 1.0
    @AppStorage("shadowContrast") var shadowContrast: Double = 2.0

    @AppStorage("stereoBorderSize") var stereoBorderSize: Double = 2.0
    @AppStorage("stereoBorderColor") var stereoBorderColor: String = "#000000FF"
    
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
    
    static let shared = AppSettings()
    
    var modelURL: URL? {
        guard !modelPath.isEmpty else { return nil }
        return URL(fileURLWithPath: modelPath)
    }
}
