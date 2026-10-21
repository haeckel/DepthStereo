import Foundation
import simd

public struct BookmarkAnimationState {
    public var position: SIMD3<Float>
    public var target: SIMD3<Float>
    public var up: SIMD3<Float>
    public var fov: Float
    public var focus: Float
    public var depth: Float
    public var roll: Float
    public var brightness: Float
    public var contrast: Float
    public var restoreBlackPoint: Float
    public var lightingEnabled: Bool
    public var lightAzimuth: Double
    public var lightElevation: Double
    public var lightIntensity: Double
    public var ambientIntensity: Double
    public var shadowContrast: Double
}

struct BookmarkAnimationEngine {
    static func evaluate(
        at progressTime: Double,
        bookmarks: [Bookmark],
        isLoop: Bool = true
    ) -> BookmarkAnimationState {
        guard !bookmarks.isEmpty else {
            return BookmarkAnimationState(
                position: SIMD3<Float>(0, 0, -3),
                target: SIMD3<Float>(0, 0, 0),
                up: SIMD3<Float>(0, -1, 0),
                fov: 25.0,
                focus: 0.0,
                depth: 30.0,
                roll: 0.0,
                brightness: 0.0,
                contrast: 0.0,
                restoreBlackPoint: 0.0,
                lightingEnabled: false,
                lightAzimuth: 45.0,
                lightElevation: 50.0,
                lightIntensity: 2.10,
                ambientIntensity: 2.20,
                shadowContrast: 2.0
            )
        }

        func stateFromBookmark(_ b: Bookmark) -> BookmarkAnimationState {
            let pos = b.position.count >= 3 ? SIMD3<Float>(Float(b.position[0]), Float(b.position[1]), Float(b.position[2])) : SIMD3<Float>(0, 0, -3)
            let tgt = b.target.count >= 3 ? SIMD3<Float>(Float(b.target[0]), Float(b.target[1]), Float(b.target[2])) : SIMD3<Float>(0, 0, 0)
            let up = b.up.count >= 3 ? SIMD3<Float>(Float(b.up[0]), Float(b.up[1]), Float(b.up[2])) : SIMD3<Float>(0, -1, 0)
            let br = Float(b.brightness ?? 0.0)
            let co = Float(b.contrast ?? 0.0)
            let bp = Float(b.restoreBlackPoint ?? 0.0)
            return BookmarkAnimationState(
                position: pos,
                target: tgt,
                up: up,
                fov: Float(b.fov),
                focus: Float(b.focus),
                depth: Float(b.depth),
                roll: Float(b.roll),
                brightness: br,
                contrast: co,
                restoreBlackPoint: bp,
                lightingEnabled: b.lightingEnabled ?? false,
                lightAzimuth: b.lightAzimuth ?? 45.0,
                lightElevation: b.lightElevation ?? 50.0,
                lightIntensity: b.lightIntensity ?? 2.10,
                ambientIntensity: b.ambientIntensity ?? 2.20,
                shadowContrast: b.shadowContrast ?? 2.0
            )
        }

        if bookmarks.count == 1 {
            return stateFromBookmark(bookmarks[0])
        }

        let count = bookmarks.count
        let segmentCount = isLoop ? count : count - 1
        guard segmentCount > 0 else {
            return stateFromBookmark(bookmarks[0])
        }

        var segmentDurations: [Double] = []
        for j in 0..<segmentCount {
            let wait = max(0.0, bookmarks[j].waitTime)
            let dur = max(0.001, bookmarks[j].duration)
            segmentDurations.append(wait + dur)
        }
        let totalDuration = segmentDurations.reduce(0, +)
        guard totalDuration > 0.0001 else {
            return stateFromBookmark(bookmarks[0])
        }

        var t = progressTime.truncatingRemainder(dividingBy: totalDuration)
        if t < 0 { t += totalDuration }

        var cumTime = 0.0
        var segIndex = 0
        var localProgress = 0.0

        for j in 0..<segmentCount {
            let dur = segmentDurations[j]
            if t <= cumTime + dur || j == segmentCount - 1 {
                segIndex = j
                localProgress = min(1.0, max(0.0, (t - cumTime) / dur))
                break
            }
            cumTime += dur
        }

        let nextIndex = (segIndex + 1) % count
        let b1 = bookmarks[segIndex]
        let b2 = bookmarks[nextIndex]

        let wait = max(0.0, b1.waitTime)
        let totalSeg = segmentDurations[segIndex]
        let waitRatio = totalSeg > 0 ? wait / totalSeg : 0

        var moveT = 0.0
        if localProgress > waitRatio {
            let activeFraction = 1.0 - waitRatio
            let rawMoveT = activeFraction > 0.0001 ? (localProgress - waitRatio) / activeFraction : 1.0
            let interp = b1.interpolation.lowercased()
            if interp == "linear" {
                moveT = rawMoveT
            } else if interp == "easein" || interp == "ease_in" {
                moveT = pow(rawMoveT, 3.0)
            } else if interp == "easeout" || interp == "ease_out" {
                moveT = 1.0 - pow(1.0 - rawMoveT, 3.0)
            } else {
                // Classic cubic smoothstep
                moveT = rawMoveT * rawMoveT * (3.0 - 2.0 * rawMoveT)
            }
        } else {
            moveT = 0.0
        }

        let fMoveT = Float(moveT)

        let p1 = b1.position.count >= 3 ? SIMD3<Float>(Float(b1.position[0]), Float(b1.position[1]), Float(b1.position[2])) : SIMD3<Float>(0, 0, -3)
        let p2 = b2.position.count >= 3 ? SIMD3<Float>(Float(b2.position[0]), Float(b2.position[1]), Float(b2.position[2])) : p1
        let pos = simd_mix(p1, p2, SIMD3<Float>(repeating: fMoveT))

        let t1 = b1.target.count >= 3 ? SIMD3<Float>(Float(b1.target[0]), Float(b1.target[1]), Float(b1.target[2])) : SIMD3<Float>(0, 0, 0)
        let t2 = b2.target.count >= 3 ? SIMD3<Float>(Float(b2.target[0]), Float(b2.target[1]), Float(b2.target[2])) : t1
        let tgt = simd_mix(t1, t2, SIMD3<Float>(repeating: fMoveT))

        let u1 = b1.up.count >= 3 ? SIMD3<Float>(Float(b1.up[0]), Float(b1.up[1]), Float(b1.up[2])) : SIMD3<Float>(0, -1, 0)
        let u2 = b2.up.count >= 3 ? SIMD3<Float>(Float(b2.up[0]), Float(b2.up[1]), Float(b2.up[2])) : u1
        let mixedUp = simd_mix(u1, u2, SIMD3<Float>(repeating: fMoveT))
        let up = length(mixedUp) > 0.0001 ? simd_normalize(mixedUp) : SIMD3<Float>(0, -1, 0)

        let fov = Float(b1.fov) + Float(b2.fov - b1.fov) * fMoveT
        let focus = Float(b1.focus) + Float(b2.focus - b1.focus) * fMoveT
        let depth = Float(b1.depth) + Float(b2.depth - b1.depth) * fMoveT
        let roll = Float(b1.roll) + Float(b2.roll - b1.roll) * fMoveT

        let br1 = Float(b1.brightness ?? 0.0)
        let br2 = Float(b2.brightness ?? 0.0)
        let brightness = br1 + (br2 - br1) * fMoveT

        let co1 = Float(b1.contrast ?? 0.0)
        let co2 = Float(b2.contrast ?? 0.0)
        let contrast = co1 + (co2 - co1) * fMoveT

        let bp1 = Float(b1.restoreBlackPoint ?? 0.0)
        let bp2 = Float(b2.restoreBlackPoint ?? 0.0)
        let restoreBlackPoint = bp1 + (bp2 - bp1) * fMoveT

        let lEnabled1 = b1.lightingEnabled ?? false
        let lEnabled2 = b2.lightingEnabled ?? lEnabled1
        let lightingEnabled = moveT >= 0.5 ? lEnabled2 : lEnabled1

        let az1 = b1.lightAzimuth ?? 45.0
        let az2 = b2.lightAzimuth ?? az1
        var diffAz = az2 - az1
        while diffAz > 180 { diffAz -= 360 }
        while diffAz < -180 { diffAz += 360 }
        var finalAz = (az1 + diffAz * moveT).truncatingRemainder(dividingBy: 360)
        if finalAz < 0 { finalAz += 360 }

        let el1 = b1.lightElevation ?? 50.0
        let el2 = b2.lightElevation ?? el1
        let lightElevation = el1 + (el2 - el1) * moveT

        let li1 = b1.lightIntensity ?? 2.10
        let li2 = b2.lightIntensity ?? li1
        let lightIntensity = li1 + (li2 - li1) * moveT

        let ai1 = b1.ambientIntensity ?? 2.20
        let ai2 = b2.ambientIntensity ?? ai1
        let ambientIntensity = ai1 + (ai2 - ai1) * moveT

        let sc1 = b1.shadowContrast ?? 2.0
        let sc2 = b2.shadowContrast ?? sc1
        let shadowContrast = sc1 + (sc2 - sc1) * moveT

        return BookmarkAnimationState(
            position: pos,
            target: tgt,
            up: up,
            fov: fov,
            focus: focus,
            depth: depth,
            roll: roll,
            brightness: brightness,
            contrast: contrast,
            restoreBlackPoint: restoreBlackPoint,
            lightingEnabled: lightingEnabled,
            lightAzimuth: finalAz,
            lightElevation: lightElevation,
            lightIntensity: lightIntensity,
            ambientIntensity: ambientIntensity,
            shadowContrast: shadowContrast
        )
    }
}
