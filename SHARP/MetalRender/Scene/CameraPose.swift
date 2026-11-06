import Foundation
import simd

public struct CameraPose: Sendable {
    public var position: SIMD3<Float>
    public var target: SIMD3<Float>
    public var up: SIMD3<Float>
    public var fov: Float
    public var focus: Float
    public var depth: Float
    public var roll: Float
    public var isPlayback: Bool

    public init(position: SIMD3<Float>,
                target: SIMD3<Float>,
                up: SIMD3<Float>,
                fov: Float,
                focus: Float,
                depth: Float,
                roll: Float,
                isPlayback: Bool = false) {
        self.position = position
        self.target = target
        self.up = up
        self.fov = fov
        self.focus = focus
        self.depth = depth
        self.roll = roll
        self.isPlayback = isPlayback
    }
}

public extension Notification.Name {
    static let cameraPoseUpdated = Notification.Name("DepthStereoCameraPoseUpdated")
}
