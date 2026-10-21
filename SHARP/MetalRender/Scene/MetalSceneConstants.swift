import Foundation
import SwiftUI
import simd

enum MetalSceneConstants {
    static let maxSimultaneousRenders = 3
    static let rotationPerSecond = Angle(degrees: 7)
    static let rotationAxis = SIMD3<Float>(0, 1, 0)
    static let fovy = Angle(degrees: 45)
    static let modelCenterZ: Float = -3.0
    static let farZ: Float = 1000.0

    // Orbit controls
    static let minOrbitDistance: Float = 0.5
    static let maxOrbitDistance: Float = 40.0
    static let orbitPitchLimit = Angle(degrees: 89)
    static let orbitPanSensitivity: Float = 0.01

    static let orbitScrollZoomSensitivity: Float = 0.99
    static let panArrowKeyStep: Float = 30.0

    // Stereo rendering
    static let defaultEyeSeparation: Float = 0.065
    static let defaultFocusDistance: Float = 3.0
}
