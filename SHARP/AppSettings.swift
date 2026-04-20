import Foundation
import SwiftUI

class AppSettings: ObservableObject {
    @AppStorage("modelPath") var modelPath: String = ""
    @AppStorage("stereoMode") var stereoMode: Int = 0
    @AppStorage("isSwapped") var isSwapped: Bool = false
    @AppStorage("focus") var focus: Double = 0.0
    @AppStorage("depth") var depth: Double = 30.0
    @AppStorage("roll") var roll: Double = 0.0
    @AppStorage("backgroundColor") var backgroundColor: String = "#000000FF"
    @AppStorage("backgroundColorBottom") var backgroundColorBottom: String = "#333333FF"
    @AppStorage("bgMode") var bgMode: Int = 0 // 0: Solid, 1: Gradient
    @AppStorage("displayMode") var displayMode: Int = 0
    @AppStorage("fov") var fov: Double = 45.0
    @AppStorage("zoomSensitivity") var zoomSensitivity: Double = 0.5
    @AppStorage("isShowingTimeline") var isShowingTimeline: Bool = true

    @AppStorage("stereoBorderSize") var stereoBorderSize: Double = 2.0

    @AppStorage("stereoBorderColor") var stereoBorderColor: String = "#000000FF"
    
    @Published var isModelLoaded: Bool = false
    @Published var currentProjectPath: String? = nil
    @Published var isDirty: Bool = false
    
    var currentProjectURL: URL? {
        guard let path = currentProjectPath else { return nil }
        return URL(fileURLWithPath: path)
    }
    
    var isSharpMode: Bool {
        displayMode == 0
    }
    
    static let shared = AppSettings()
    
    var modelURL: URL? {
        guard !modelPath.isEmpty else { return nil }
        return URL(fileURLWithPath: modelPath)
    }
}
