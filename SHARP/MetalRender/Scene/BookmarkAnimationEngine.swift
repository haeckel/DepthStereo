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
    public var modelOffsetX: Float
    public var modelOffsetY: Float
    public var modelOffsetZ: Float
    public var modelScale: Float

    public init(
        position: SIMD3<Float> = SIMD3<Float>(0, 0, -3),
        target: SIMD3<Float> = SIMD3<Float>(0, 0, 0),
        up: SIMD3<Float> = SIMD3<Float>(0, -1, 0),
        fov: Float = 25.0,
        focus: Float = 0.0,
        depth: Float = 12.0,
        roll: Float = 0.0,
        brightness: Float = 0.0,
        contrast: Float = 0.0,
        restoreBlackPoint: Float = 0.0,
        lightingEnabled: Bool = false,
        lightAzimuth: Double = 45.0,
        lightElevation: Double = 50.0,
        lightIntensity: Double = 2.10,
        ambientIntensity: Double = 2.20,
        shadowContrast: Double = 2.0,
        modelOffsetX: Float = 0.0,
        modelOffsetY: Float = 0.0,
        modelOffsetZ: Float = 0.0,
        modelScale: Float = 1.0
    ) {
        self.position = position
        self.target = target
        self.up = up
        self.fov = fov
        self.focus = focus
        self.depth = depth
        self.roll = roll
        self.brightness = brightness
        self.contrast = contrast
        self.restoreBlackPoint = restoreBlackPoint
        self.lightingEnabled = lightingEnabled
        self.lightAzimuth = lightAzimuth
        self.lightElevation = lightElevation
        self.lightIntensity = lightIntensity
        self.ambientIntensity = ambientIntensity
        self.shadowContrast = shadowContrast
        self.modelOffsetX = modelOffsetX
        self.modelOffsetY = modelOffsetY
        self.modelOffsetZ = modelOffsetZ
        self.modelScale = modelScale
    }
}

struct BookmarkAnimationEngine {

    /// WebGL版 (AnimationManager) の全9種類イージング関数を忠実に再現
    static func evaluateEasing(progress: Double, interpolation: String) -> Double {
        let t = min(1.0, max(0.0, progress))
        let interp = interpolation.lowercased()
        switch interp {
        case "linear":
            return t
        case "easein", "ease_in":
            // Cubic Ease In
            return pow(t, 3.0)
        case "easeout", "ease_out":
            // Cubic Ease Out
            return 1.0 - pow(1.0 - t, 3.0)
        case "elastic":
            // Elastic Out
            if t == 0 { return 0 }
            if t == 1 { return 1 }
            let c4 = (2.0 * Double.pi) / 3.0
            return pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * c4) + 1.0
        case "bounce":
            // Bounce Out
            let n1 = 7.5625
            let d1 = 2.75
            if t < 1.0 / d1 {
                return n1 * t * t
            } else if t < 2.0 / d1 {
                let t2 = t - 1.5 / d1
                return n1 * t2 * t2 + 0.75
            } else if t < 2.5 / d1 {
                let t2 = t - 2.25 / d1
                return n1 * t2 * t2 + 0.9375
            } else {
                let t2 = t - 2.625 / d1
                return n1 * t2 * t2 + 0.984375
            }
        case "step", "constant", "hold":
            // Step / Constant (中間点で瞬間切り替え)
            return t >= 0.5 ? 1.0 : 0.0
        case "bullettime", "bullet_time":
            // Bullet Time (中央付近で極端にスローになる時間変調)
            return pow(t - 0.5, 3.0) * 4.0 + 0.5
        default:
            // Default / Smooth: Classic cubic smoothstep easing
            return t * t * (3.0 - 2.0 * t)
        }
    }

    /// 1サイクル分のアニメーション時間（秒）を算出して返す
    static func oneCycleDuration(for bookmarks: [Bookmark], isLoop: Bool) -> Double {
        guard !bookmarks.isEmpty else { return 0.0 }
        if bookmarks.count == 1 {
            return max(0.0, bookmarks[0].waitTime) + max(0.001, bookmarks[0].duration)
        }
        let segmentCount = isLoop ? bookmarks.count : max(0, bookmarks.count - 1)
        var total = 0.0
        for j in 0..<segmentCount {
            total += max(0.0, bookmarks[j].waitTime) + max(0.001, bookmarks[j].duration)
        }
        return total
    }

    /// 指定時刻 progressTime におけるアニメーション状態を評価して返す
    static func evaluate(
        at progressTime: Double,
        bookmarks: [Bookmark],
        isLoop: Bool = true
    ) -> BookmarkAnimationState {
        guard !bookmarks.isEmpty else {
            return BookmarkAnimationState()
        }

        func stateFromBookmark(_ b: Bookmark) -> BookmarkAnimationState {
            let pos = b.position.count >= 3 ? SIMD3<Float>(Float(b.position[0]), Float(b.position[1]), Float(b.position[2])) : SIMD3<Float>(0, 0, -3)
            let tgt = b.target.count >= 3 ? SIMD3<Float>(Float(b.target[0]), Float(b.target[1]), Float(b.target[2])) : SIMD3<Float>(0, 0, 0)
            let rad = Float(b.roll) * Float.pi / 180.0
            let up = SIMD3<Float>(sinf(rad), -cosf(rad), 0.0)
            return BookmarkAnimationState(
                position: pos,
                target: tgt,
                up: up,
                fov: Float(b.fov),
                focus: Float(b.focus),
                depth: Float(b.depth),
                roll: Float(b.roll),
                brightness: Float(b.brightness ?? 0.0),
                contrast: Float(b.contrast ?? 0.0),
                restoreBlackPoint: Float(b.restoreBlackPoint ?? 0.0),
                lightingEnabled: b.lightingEnabled ?? false,
                lightAzimuth: b.lightAzimuth ?? 45.0,
                lightElevation: b.lightElevation ?? 50.0,
                lightIntensity: b.lightIntensity ?? 2.10,
                ambientIntensity: b.ambientIntensity ?? 2.20,
                shadowContrast: b.shadowContrast ?? 2.0,
                modelOffsetX: Float(b.modelOffsetX),
                modelOffsetY: Float(b.modelOffsetY),
                modelOffsetZ: Float(b.modelOffset),
                modelScale: Float(b.modelScale > 0 ? b.modelScale : 1.0)
            )
        }

        if bookmarks.count == 1 {
            let b1 = bookmarks[0]
            var state = stateFromBookmark(b1)
            let wait = max(0.0, b1.waitTime)
            let dur = max(0.001, wait + b1.duration)
            let cycleTime: Double
            if isLoop {
                var rem = progressTime.truncatingRemainder(dividingBy: dur)
                if rem < 0 { rem += dur }
                cycleTime = rem
            } else {
                cycleTime = min(dur, max(0.0, progressTime))
            }
            let t: Double
            if cycleTime <= wait {
                t = 0.0
            } else {
                let activeDur = max(0.001, b1.duration)
                t = min(1.0, max(0.0, (cycleTime - wait) / activeDur))
            }

            // 単一キーフレームでのプリセットモーション適用
            applyPresetMotion(
                basePos: state.position,
                baseTarget: state.target,
                upVector: state.up,
                bookmark: b1,
                localT: t,
                progressTime: progressTime,
                isSingleBookmark: true,
                state: &state
            )
            return state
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

        let t: Double
        if isLoop {
            var rem = progressTime.truncatingRemainder(dividingBy: totalDuration)
            if rem < 0 { rem += totalDuration }
            t = rem
        } else {
            t = min(totalDuration, max(0.0, progressTime))
        }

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

        // フレームレート間引き (Local Frame Dropping)
        if b1.useFrameDrop && b1.fps > 0 {
            let steps = totalSeg * Double(b1.fps)
            if steps > 0 {
                localProgress = floor(localProgress * steps) / steps
            }
        }

        let waitRatio = totalSeg > 0 ? wait / totalSeg : 0
        var moveT = 0.0
        if localProgress > waitRatio {
            let activeFraction = 1.0 - waitRatio
            let rawMoveT = activeFraction > 0.0001 ? (localProgress - waitRatio) / activeFraction : 1.0
            moveT = evaluateEasing(progress: rawMoveT, interpolation: b1.interpolation)
        } else {
            moveT = 0.0
        }

        let fMoveT = Float(moveT)

        // 基本位置・注視点の線形補間
        let p1 = b1.position.count >= 3 ? SIMD3<Float>(Float(b1.position[0]), Float(b1.position[1]), Float(b1.position[2])) : SIMD3<Float>(0, 0, -3)
        let p2 = b2.position.count >= 3 ? SIMD3<Float>(Float(b2.position[0]), Float(b2.position[1]), Float(b2.position[2])) : p1
        let basePos = simd_mix(p1, p2, SIMD3<Float>(repeating: fMoveT))

        let t1 = b1.target.count >= 3 ? SIMD3<Float>(Float(b1.target[0]), Float(b1.target[1]), Float(b1.target[2])) : SIMD3<Float>(0, 0, 0)
        let t2 = b2.target.count >= 3 ? SIMD3<Float>(Float(b2.target[0]), Float(b2.target[1]), Float(b2.target[2])) : t1
        let baseTarget = simd_mix(t1, t2, SIMD3<Float>(repeating: fMoveT))

        // Roll（傾き）の角度差分考慮補間
        let r1 = b1.roll
        let r2 = b2.roll
        var diffRoll = (r2 - r1).truncatingRemainder(dividingBy: 360)
        if diffRoll > 180 { diffRoll -= 360 }
        if diffRoll < -180 { diffRoll += 360 }
        let finalRoll = r1 + diffRoll * moveT
        let rad = finalRoll * Double.pi / 180.0
        let up = SIMD3<Float>(Float(sin(rad)), Float(-cos(rad)), 0.0)

        // FOV, Focus, Depth
        let fov = Float(b1.fov) + Float(b2.fov - b1.fov) * fMoveT
        let focus = Float(b1.focus) + Float(b2.focus - b1.focus) * fMoveT
        let depth = Float(b1.depth) + Float(b2.depth - b1.depth) * fMoveT

        // Color grading
        let br1 = Float(b1.brightness ?? 0.0)
        let br2 = Float(b2.brightness ?? 0.0)
        let brightness = br1 + (br2 - br1) * fMoveT

        let co1 = Float(b1.contrast ?? 0.0)
        let co2 = Float(b2.contrast ?? 0.0)
        let contrast = co1 + (co2 - co1) * fMoveT

        let bp1 = Float(b1.restoreBlackPoint ?? 0.0)
        let bp2 = Float(b2.restoreBlackPoint ?? 0.0)
        let restoreBlackPoint = bp1 + (bp2 - bp1) * fMoveT

        // Lighting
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

        // Model offset & scale
        let mOx1 = Float(b1.modelOffsetX)
        let mOx2 = Float(b2.modelOffsetX)
        let modelOffsetX = mOx1 + (mOx2 - mOx1) * fMoveT

        let mOy1 = Float(b1.modelOffsetY)
        let mOy2 = Float(b2.modelOffsetY)
        let modelOffsetY = mOy1 + (mOy2 - mOy1) * fMoveT

        let mOz1 = Float(b1.modelOffset)
        let mOz2 = Float(b2.modelOffset)
        let modelOffsetZ = mOz1 + (mOz2 - mOz1) * fMoveT

        let mScale1 = Float(b1.modelScale > 0 ? b1.modelScale : 1.0)
        let mScale2 = Float(b2.modelScale > 0 ? b2.modelScale : 1.0)
        let modelScale = mScale1 + (mScale2 - mScale1) * fMoveT

        var state = BookmarkAnimationState(
            position: basePos,
            target: baseTarget,
            up: up,
            fov: fov,
            focus: focus,
            depth: depth,
            roll: Float(finalRoll),
            brightness: brightness,
            contrast: contrast,
            restoreBlackPoint: restoreBlackPoint,
            lightingEnabled: lightingEnabled,
            lightAzimuth: finalAz,
            lightElevation: lightElevation,
            lightIntensity: lightIntensity,
            ambientIntensity: ambientIntensity,
            shadowContrast: shadowContrast,
            modelOffsetX: modelOffsetX,
            modelOffsetY: modelOffsetY,
            modelOffsetZ: modelOffsetZ,
            modelScale: modelScale
        )

        // プリセットモーション効果 (orbit, pan, swing, infinity, circular_swing, pulse) の適用
        applyPresetMotion(
            basePos: basePos,
            baseTarget: baseTarget,
            upVector: up,
            bookmark: b1,
            localT: moveT,
            progressTime: progressTime,
            isSingleBookmark: false,
            state: &state
        )

        return state
    }

    /// 各種プリセットモーションおよび手ブレ効果の適用
    private static func applyPresetMotion(
        basePos: SIMD3<Float>,
        baseTarget: SIMD3<Float>,
        upVector: SIMD3<Float>,
        bookmark: Bookmark,
        localT: Double,
        progressTime: Double,
        isSingleBookmark: Bool,
        state: inout BookmarkAnimationState
    ) {
        let preset = bookmark.videoPreset.lowercased()
        let distance = simd_distance(basePos, baseTarget)
        guard distance > 0.0001 else { return }

        let baseDir = simd_normalize(basePos - baseTarget)
        let repeats = max(0.1, bookmark.repeats)
        let moveAmount = Float(bookmark.moveAmount)
        let orbitDirection = Float(bookmark.orbitDirection)

        if preset != "bookmark" && preset != "handheld" {
            switch preset {
            case "orbit":
                let totalAngle = Float(bookmark.orbitAngle) * orbitDirection * Float(repeats)
                let angleRad = (totalAngle * Float.pi) / 180.0
                let currentAngle = Float(localT) * angleRad
                // 水平回転クォータニオン
                let rotQuat = simd_quaternion(currentAngle, SIMD3<Float>(0, 1, 0))
                let rotatedDir = simd_act(rotQuat, baseDir)
                state.position = baseTarget + rotatedDir * distance
                state.target = baseTarget

            case "pan":
                let rightDir = simd_normalize(simd_cross(upVector, baseDir))
                let upDir = simd_normalize(simd_cross(baseDir, rightDir))
                let moveDir = bookmark.moveAxis.lowercased() == "vertical" ? upDir : rightDir
                let axisScale: Float = bookmark.moveAxis.lowercased() == "vertical" ? 0.028 : 0.045
                let panDist = Float(sin(localT * Double.pi * 2.0 * repeats)) * distance * axisScale * moveAmount
                state.position = basePos
                let lookTarget = baseTarget + moveDir * panDist
                let lookDir = simd_normalize(lookTarget - basePos)
                state.target = basePos + lookDir * distance

            case "swing":
                let s = Float(bookmark.swingPivot)
                let pDist: Float = (s >= 0.0) ? pow(s, 1.3) * distance * 2.5 : max(-1.0, s) * 0.7 * distance
                let R = max(distance * 0.3, distance + pDist)
                let axisScale: Float = bookmark.moveAxis.lowercased() == "vertical" ? 0.04 : 0.065
                let bTrans = moveAmount * distance * axisScale
                let rightDir = simd_normalize(simd_cross(baseDir, upVector))
                let upDir = simd_normalize(upVector)
                let moveDir = bookmark.moveAxis.lowercased() == "vertical" ? upDir : rightDir
                let rotAxis = simd_normalize(simd_cross(baseDir, moveDir))
                let angle = (Float(sin(localT * Double.pi * 2.0 * repeats)) * bTrans) / R
                let pPos = baseTarget + (-baseDir) * pDist
                let rotQuat = simd_quaternion(angle, rotAxis)
                let relPos = simd_act(rotQuat, basePos - pPos)
                let newCamPos = pPos + relPos
                state.position = newCamPos
                let nLookDir = simd_normalize(pPos - newCamPos)
                state.target = newCamPos + nLookDir * distance

            case "infinity":
                let s = Float(bookmark.swingPivot)
                let pDist: Float = (s >= 0.0) ? pow(s, 1.3) * distance * 2.5 : max(-1.0, s) * 0.7 * distance
                let bTrans = moveAmount * distance * 0.055
                let offX = Float(sin(localT * Double.pi * 2.0 * repeats)) * bTrans
                let offY = Float(sin(localT * Double.pi * 4.0 * repeats)) * (bTrans * 0.4)
                let rightDir = simd_normalize(simd_cross(baseDir, upVector))
                let upDir = simd_normalize(upVector)
                let linearCamPos = basePos + rightDir * offX + upDir * offY
                let pPos = baseTarget + (-baseDir) * pDist
                let rayToCam = simd_normalize(linearCamPos - pPos)
                let newCamPos = pPos + rayToCam * max(distance + pDist, distance * 0.3)
                state.position = newCamPos
                let nLookDir = simd_normalize(pPos - newCamPos)
                state.target = newCamPos + nLookDir * distance

            case "pulse":
                let zoom = 1.0 + Float(sin(localT * Double.pi * 2.0 * repeats)) * 0.08 * moveAmount
                state.position = baseTarget + baseDir * (distance * zoom)
                state.target = baseTarget

            case "circular_swing":
                let s = Float(bookmark.swingPivot)
                let pDist: Float = (s >= 0.0) ? pow(s, 1.3) * distance * 2.5 : max(-1.0, s) * 0.7 * distance
                let radiusScale = Float(sin(localT * Double.pi * repeats))
                let radius = moveAmount * distance * 0.24 * radiusScale
                let angle = Float(localT * Double.pi * 2.0 * repeats) * orbitDirection
                let rightDir = simd_normalize(simd_cross(baseDir, upVector))
                let upDir = simd_normalize(upVector)
                let offX = cos(angle) * radius
                let offY = sin(angle) * (radius * 0.6)
                let linearCamPos = basePos + rightDir * offX + upDir * offY
                let pPos = baseTarget + (-baseDir) * pDist
                let rayToCam = simd_normalize(linearCamPos - pPos)
                let newCamPos = pPos + rayToCam * max(distance + pDist, distance * 0.3)
                state.position = newCamPos
                let nLookDir = simd_normalize(pPos - newCamPos)
                state.target = newCamPos + nLookDir * distance

            default:
                break
            }
        }

        // 手ブレ効果 (Camera Shake)
        if bookmark.useCameraShake {
            let spd = bookmark.shakeSpeed > 0 ? Double(bookmark.shakeSpeed) : 5.0
            let shakeT = isSingleBookmark ? progressTime : localT
            let sTime = shakeT * spd
            let amt = (bookmark.shakeAmount > 0 ? bookmark.shakeAmount : 0.3) * 0.03
            let sX = (sin(sTime * 1.1) * 0.5 + sin(sTime * 2.3) * 0.3 + cos(sTime * 3.7) * 0.2) * amt
            let sY = (cos(sTime * 1.2) * 0.5 + sin(sTime * 2.1) * 0.3 + sin(sTime * 3.4) * 0.2) * amt * 0.65
            let sZ = (sin(sTime * 1.3) * 0.5 + cos(sTime * 2.2) * 0.3 + cos(sTime * 3.5) * 0.2) * amt * 0.5
            let shakeOffset = SIMD3<Float>(Float(sX), Float(sY), Float(sZ))
            state.position += shakeOffset
            state.target += shakeOffset * 0.4
        }
    }
}
