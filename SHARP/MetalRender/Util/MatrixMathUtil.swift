import simd

// Generic matrix math utility functions; from Apple sample code

func matrix4x4_rotation(radians: Float, axis: SIMD3<Float>) -> matrix_float4x4 {
    let unitAxis = normalize(axis)
    let ct = cosf(radians)
    let st = sinf(radians)
    let ci = 1 - ct
    let x = unitAxis.x, y = unitAxis.y, z = unitAxis.z
    return matrix_float4x4.init(columns:(vector_float4(    ct + x * x * ci, y * x * ci + z * st, z * x * ci - y * st, 0),
                                         vector_float4(x * y * ci - z * st,     ct + y * y * ci, z * y * ci + x * st, 0),
                                         vector_float4(x * z * ci + y * st, y * z * ci - x * st,     ct + z * z * ci, 0),
                                         vector_float4(                  0,                   0,                   0, 1)))
}

func matrix4x4_translation(_ translationX: Float, _ translationY: Float, _ translationZ: Float) -> matrix_float4x4 {
    return matrix_float4x4.init(columns:(vector_float4(1, 0, 0, 0),
                                         vector_float4(0, 1, 0, 0),
                                         vector_float4(0, 0, 1, 0),
                                         vector_float4(translationX, translationY, translationZ, 1)))
}

func matrix4x4_scale(_ sx: Float, _ sy: Float, _ sz: Float) -> matrix_float4x4 {
    return matrix_float4x4.init(columns:(vector_float4(sx, 0, 0, 0),
                                         vector_float4(0, sy, 0, 0),
                                         vector_float4(0, 0, sz, 0),
                                         vector_float4(0, 0, 0, 1)))
}

func matrix_look_at(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> matrix_float4x4 {
    let forward = target - eye
    let forwardLen = length(forward)
    guard forwardLen > 0.0001 else {
        return matrix_identity_float4x4
    }
    let z = normalize(-forward) // z points away from target in right-handed system
    var upNorm = normalize(up)
    var x = cross(upNorm, z)
    if length(x) < 0.0001 {
        // Degenerate up vector, fallback
        upNorm = SIMD3<Float>(0, 1, 0)
        x = cross(upNorm, z)
        if length(x) < 0.0001 {
            upNorm = SIMD3<Float>(1, 0, 0)
            x = cross(upNorm, z)
        }
    }
    x = normalize(x)
    let y = cross(z, x)

    return matrix_float4x4(columns: (
        SIMD4<Float>(x.x, y.x, z.x, 0),
        SIMD4<Float>(x.y, y.y, z.y, 0),
        SIMD4<Float>(x.z, y.z, z.z, 0),
        SIMD4<Float>(-dot(x, eye), -dot(y, eye), -dot(z, eye), 1)
    ))
}

func matrix_perspective_right_hand(fovyRadians fovy: Float, aspectRatio: Float, nearZ: Float, farZ: Float,
                                   shearX: Float) -> matrix_float4x4 {
    let ys = 1.0 / tanf(fovy * 0.5)
    let xs = ys / aspectRatio
    let zs = farZ / (nearZ - farZ)
    return matrix_float4x4(columns: (
        vector_float4(xs,     0,  0,              0),
        vector_float4( 0,    ys,  0,              0),
        vector_float4(shearX, 0, zs,             -1),
        vector_float4( 0,     0, zs * nearZ,      0)
    ))
}

/// - Parameters:
///   - eyeShift: This eye's horizontal camera offset (see `MetalKitSceneRenderer.eyeViewMatrices`).
///   - focusDistance: The depth (in the same units as `eyeShift`) at which left/right images should
///     have zero parallax. Shifts the frustum off-axis so that points at this depth line up between
///     eyes, instead of only converging at infinity. Has no effect when `eyeShift` is 0.
///   - headOffset: Displacement of the viewer's eye from its neutral position, in view space
///     (x right, y up, z toward the viewer), in the same units as `planeDistance`. The screen is treated
///     as a window fixed at `planeDistance`: the frustum is skewed (and widened/narrowed for z) so that
///     the window stays put while the eye moves, giving true head-coupled parallax. The caller must also
///     translate the view matrix by `-headOffset`.
///   - planeDistance: Depth of the window plane (the model's center), used with `headOffset`.
func matrix_perspective_right_hand(fovyRadians fovy: Float, aspectRatio: Float, nearZ: Float, farZ: Float,
                                   eyeShift: Float = 0, focusDistance: Float = 1,
                                   headOffset: SIMD3<Float> = .zero, planeDistance: Float = 1) -> matrix_float4x4 {
    let t = tanf(fovy * 0.5)
    // Moving the eye toward/away from the window plane changes its distance to the plane, which
    // widens/narrows the frustum while the window itself stays the same size.
    let planeScale = planeDistance > 0 ? max(1 + headOffset.z / planeDistance, 0.2) : 1
    let ys = planeScale / t
    let xs = ys / aspectRatio
    let zs = farZ / (nearZ - farZ)
    var xShift = focusDistance != 0 ? eyeShift * xs / focusDistance : 0
    var yShift: Float = 0
    if planeDistance > 0 {
        xShift -= headOffset.x / (t * aspectRatio * planeDistance)
        yShift -= headOffset.y / (t * planeDistance)
    }
    return matrix_float4x4.init(columns:(vector_float4(xs,  0, 0,   0),
                                         vector_float4( 0, ys, 0,   0),
                                         vector_float4( xShift,  yShift, zs, -1),
                                         vector_float4( 0,  0, zs * nearZ, 0)))
}
