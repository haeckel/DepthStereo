#include <metal_stdlib>
using namespace metal;

// Matches DisplayMode.anaglyphModeIndex in DisplayMode.swift
enum AnaglyphMode: uint {
    AnaglyphModeGray = 0,
    AnaglyphModeColor = 1,
    AnaglyphModeDubois = 2,
};

struct ColorGradingParams {
    float brightness;
    float contrast;
    float restoreBlackPoint;
    float padding;
};

struct BackgroundParams {
    float4 topColor;
    float4 bottomColor;
    uint bgMode; // 0 = Solid, 1 = Gradient
    float pad0;
    float pad1;
    float pad2;
};

// Parameters for Dynamic Floating Window (DFW) to prevent window violations
struct DFWParams {
    float maskWidth;   // 0.0 ~ 0.1 (Width ratio of the floating mask)
    float softness;    // 0.0 ~ 1.0 (Edge gradient softness)
    uint enabled;      // 0 = Off, 1 = On
    float pad0;
};

// Applies Dynamic Floating Window (DFW) proscenium mask
// Ensures true black borders across anaglyph, polarized, and SBS formats
// while maintaining stereoscopic floating window disparity (pre-screen proscenium).
// eye: 0 = Left Eye, 1 = Right Eye
// isSBS: false = Full overlay (Anaglyph, Polarized), true = Separate viewports (SBS, LRRL)
static inline float4 applyDFW(float4 color, float u, uint eye, DFWParams dfw, bool isSBS = false) {
    if (dfw.enabled == 0 || dfw.maskWidth <= 0.0001f) {
        return color;
    }
    float w = dfw.maskWidth;
    float wBlack = w * 0.45f; // 最外端の共通黒枠幅（アナグリフの偽色・偏光の縞を防ぐ完全な黒帯）
    
    // 画面左端 (u near 0.0)
    float dLeft = u;
    float factorLeft = 1.0f;
    if (eye == 0) {
        // 左眼 (主遮蔽): wBlack から w にかけてゆっくり立ち上がる（手前の窓枠）
        if (dLeft < wBlack) {
            factorLeft = 0.0f;
        } else if (dLeft < w) {
            factorLeft = smoothstep(wBlack, w, dLeft);
        }
    } else if (!isSBS) {
        // 右眼 (アナグリフ・偏光時のみ): 最外端を黒にして偽色や縞を防ぎ、素早く立ち上がる
        if (dLeft < wBlack) {
            factorLeft = 0.0f;
        } else {
            float wTrans = wBlack + (w - wBlack) * 0.35f;
            if (dLeft < wTrans) {
                factorLeft = smoothstep(wBlack, wTrans, dLeft);
            }
        }
    }
    
    // 画面右端 (u near 1.0)
    float dRight = 1.0f - u;
    float factorRight = 1.0f;
    if (eye == 1) {
        // 右眼 (主遮蔽): wBlack から w にかけてゆっくり立ち上がる（手前の窓枠）
        if (dRight < wBlack) {
            factorRight = 0.0f;
        } else if (dRight < w) {
            factorRight = smoothstep(wBlack, w, dRight);
        }
    } else if (!isSBS) {
        // 左眼 (アナグリフ・偏光時のみ): 最外端を黒にして偽色や縞を防ぎ、素早く立ち上がる
        if (dRight < wBlack) {
            factorRight = 0.0f;
        } else {
            float wTrans = wBlack + (w - wBlack) * 0.35f;
            if (dRight < wTrans) {
                factorRight = smoothstep(wBlack, wTrans, dRight);
            }
        }
    }
    
    float factor = min(factorLeft, factorRight);
    color.rgb *= factor;
    return color;
}

static inline float4 blendBackground(float4 fgColor, float v, BackgroundParams bg) {
    float4 bgCol = (bg.bgMode == 0) ? bg.topColor : mix(bg.topColor, bg.bottomColor, saturate(v));
    float3 blendedRgb = fgColor.rgb + bgCol.rgb * (1.0f - fgColor.a);
    float blendedA = max(fgColor.a, bgCol.a);
    return float4(blendedRgb, blendedA);
}

static inline float3 applyColorGrading(float3 rgb, float brightness, float contrast, float restoreBlackPoint) {
    // Brightness (activeBr = brightness * 0.3)
    float uBrightness = brightness * 0.3f;
    if (uBrightness != 0.0f) {
        rgb = clamp(rgb + uBrightness, 0.0f, 1.0f);
    }
    // Contrast (activeCo = contrast * 0.5)
    float uContrast = contrast * 0.5f;
    if (uContrast != 0.0f) {
        float factor = 1.0f + uContrast;
        rgb = clamp((rgb - 0.5f) * factor + 0.5f, 0.0f, 1.0f);
    }
    // Restore Black Point (activeBP = restoreBlackPoint * 0.5)
    float uRestoreBlackPoint = restoreBlackPoint * 0.5f;
    if (uRestoreBlackPoint != 0.0f) {
        if (uRestoreBlackPoint > 0.0f) {
            rgb = clamp((rgb - uRestoreBlackPoint) / (1.0f - uRestoreBlackPoint), 0.0f, 1.0f);
        } else {
            float absBP = -uRestoreBlackPoint;
            rgb = clamp(rgb * (1.0f - absBP) + absBP, 0.0f, 1.0f);
        }
    }
    return rgb;
}

// Combines separately-rendered left/right eye images into a single red/cyan anaglyph image.
kernel void anaglyphComposite(texture2d<float, access::read> leftTexture [[texture(0)]],
                               texture2d<float, access::read> rightTexture [[texture(1)]],
                               texture2d<float, access::write> outTexture [[texture(2)]],
                               constant uint &mode [[buffer(0)]],
                               constant ColorGradingParams &colorParams [[buffer(1)]],
                               constant BackgroundParams &bgParams [[buffer(2)]],
                               constant DFWParams &dfwParams [[buffer(3)]],
                               uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) {
        return;
    }

    float4 left = leftTexture.read(gid);
    float4 right = rightTexture.read(gid);

    left.rgb = applyColorGrading(left.rgb, colorParams.brightness, colorParams.contrast, colorParams.restoreBlackPoint);
    right.rgb = applyColorGrading(right.rgb, colorParams.brightness, colorParams.contrast, colorParams.restoreBlackPoint);

    float v = (float(gid.y) + 0.5f) / float(outTexture.get_height());
    left = blendBackground(left, v, bgParams);
    right = blendBackground(right, v, bgParams);

    float u = (float(gid.x) + 0.5f) / float(outTexture.get_width());
    left = applyDFW(left, u, 0, dfwParams);
    right = applyDFW(right, u, 1, dfwParams);

    float3 result;

    switch (mode) {
        case AnaglyphModeGray: {
            float leftLuminance = dot(left.rgb, float3(0.299, 0.587, 0.114));
            float rightLuminance = dot(right.rgb, float3(0.299, 0.587, 0.114));
            result = float3(leftLuminance, rightLuminance, rightLuminance);
            break;
        }
        case AnaglyphModeDubois: {
            // Eric Dubois' least-squares-fit matrices for red/cyan anaglyphs.
            float3x3 leftMatrix = float3x3(float3( 0.437, -0.062, -0.048),
                                            float3( 0.449, -0.062, -0.050),
                                            float3( 0.164, -0.024, -0.017));
            float3x3 rightMatrix = float3x3(float3(-0.011,  0.377, -0.026),
                                             float3(-0.032,  0.761, -0.093),
                                             float3(-0.007,  0.009,  1.234));
            result = leftMatrix * left.rgb + rightMatrix * right.rgb;
            break;
        }
        default: { // AnaglyphModeColor
            result = float3(left.r, right.g, right.b);
            break;
        }
    }

    outTexture.write(float4(saturate(result), 1.0), gid);
}

// Uniforms for LR/RL (4-Way Grid) composite
struct LRRLUniforms {
    float4 borderColor;
    float borderSize;
    uint isSwapped;
    float brightness;
    float contrast;
    float restoreBlackPoint;
    float pad0;
    float pad1;
    float pad2;
};

// Combines separately-rendered left/right eye images into a 4-Way Grid (Top: LR Parallel, Bottom: RL Cross-eyed)
kernel void lrrlComposite(texture2d<float, access::sample> leftTexture [[texture(0)]],
                          texture2d<float, access::sample> rightTexture [[texture(1)]],
                          texture2d<float, access::write> outTexture [[texture(2)]],
                          constant LRRLUniforms &uniforms [[buffer(0)]],
                          constant BackgroundParams &bgParams [[buffer(1)]],
                          constant DFWParams &dfwParams [[buffer(2)]],
                          uint2 gid [[thread_position_in_grid]])
{
    uint outWidth = outTexture.get_width();
    uint outHeight = outTexture.get_height();
    if (gid.x >= outWidth || gid.y >= outHeight) {
        return;
    }

    float2 p = float2(gid);
    float2 res = float2(outWidth, outHeight);
    float b = uniforms.borderSize;
    float bh = b * 0.5;
    float2 center = res * 0.5;

    // Draw borders (outer margin & center cross) if border size > 0
    if (b > 0.0) {
        if (p.x < b || p.x > res.x - b || p.y < b || p.y > res.y - b ||
            abs(p.x - center.x) < bh || abs(p.y - center.y) < bh) {
            outTexture.write(uniforms.borderColor, gid);
            return;
        }
    }

    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);

    float2 uv = (p + 0.5) / res;
    float2 texUv = fract(uv * 2.0);

    // Metal coordinates: y=0 is top, y=height is bottom.
    // Top row (Parallel): Left = L, Right = R
    // Bottom row (Cross-eyed): Left = R, Right = L
    bool isLeftEye;
    if (uv.y < 0.5) {
        isLeftEye = (uv.x < 0.5);
    } else {
        isLeftEye = (uv.x >= 0.5);
    }

    float4 color = isLeftEye ? leftTexture.sample(linearSampler, texUv)
                             : rightTexture.sample(linearSampler, texUv);

    color.rgb = applyColorGrading(color.rgb, uniforms.brightness, uniforms.contrast, uniforms.restoreBlackPoint);

    float v = (float(gid.y) + 0.5f) / float(outHeight);
    color = blendBackground(color, v, bgParams);

    uint eye = isLeftEye ? 0 : 1;
    color = applyDFW(color, texUv.x, eye, dfwParams, true);

    outTexture.write(color, gid);
}

// Interlaced (Polarized / Parallax Barrier) composite: alternating horizontal scanlines
// Synchronized with absolute physical screen scanline parity to ensure left/right consistency between window and fullscreen
kernel void interlacedComposite(texture2d<float, access::read> leftTexture [[texture(0)]],
                                texture2d<float, access::read> rightTexture [[texture(1)]],
                                texture2d<float, access::write> outTexture [[texture(2)]],
                                constant ColorGradingParams &colorParams [[buffer(0)]],
                                constant uint &screenYOffset [[buffer(1)]],
                                constant BackgroundParams &bgParams [[buffer(2)]],
                                constant DFWParams &dfwParams [[buffer(3)]],
                                uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) {
        return;
    }

    uint absoluteY = gid.y + screenYOffset;
    bool isLeft = ((absoluteY % 2) == 0);
    float4 color = isLeft ? leftTexture.read(gid) : rightTexture.read(gid);
    color.rgb = applyColorGrading(color.rgb, colorParams.brightness, colorParams.contrast, colorParams.restoreBlackPoint);

    float v = (float(gid.y) + 0.5f) / float(outTexture.get_height());
    color = blendBackground(color, v, bgParams);

    float u = (float(gid.x) + 0.5f) / float(outTexture.get_width());
    uint eye = isLeft ? 0 : 1;
    color = applyDFW(color, u, eye, dfwParams);

    outTexture.write(color, gid);
}

// 2D and SBS Fullscreen copy with color grading & DFW
kernel void copyComposite(texture2d<float, access::read> inTexture [[texture(0)]],
                          texture2d<float, access::write> outTexture [[texture(1)]],
                          constant ColorGradingParams &colorParams [[buffer(0)]],
                          constant BackgroundParams &bgParams [[buffer(1)]],
                          constant DFWParams &dfwParams [[buffer(2)]],
                          constant uint &isSBS [[buffer(3)]],
                          uint2 gid [[thread_position_in_grid]])
{
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    float4 color = inTexture.read(gid);
    color.rgb = applyColorGrading(color.rgb, colorParams.brightness, colorParams.contrast, colorParams.restoreBlackPoint);

    float v = (float(gid.y) + 0.5f) / float(height);
    color = blendBackground(color, v, bgParams);

    if (isSBS != 0 && dfwParams.enabled != 0) {
        uint halfWidth = width / 2;
        if (halfWidth > 0) {
            bool isLeftEye = (gid.x < halfWidth);
            float u = isLeftEye ? (float(gid.x) / float(halfWidth))
                                : (float(gid.x - halfWidth) / float(halfWidth));
            uint eye = isLeftEye ? 0 : 1;
            color = applyDFW(color, u, eye, dfwParams, true);
        }
    }

    outTexture.write(color, gid);
}

// Side-by-Side composite with color grading
kernel void sbsComposite(texture2d<float, access::sample> leftTexture [[texture(0)]],
                         texture2d<float, access::sample> rightTexture [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant ColorGradingParams &colorParams [[buffer(0)]],
                         constant uint &isSwapped [[buffer(1)]],
                         constant BackgroundParams &bgParams [[buffer(2)]],
                         constant DFWParams &dfwParams [[buffer(3)]],
                         uint2 gid [[thread_position_in_grid]])
{
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / float2(width, height);
    bool isLeft = (uv.x < 0.5);
    if (isSwapped != 0) isLeft = !isLeft;
    float2 texUv = float2(fract(uv.x * 2.0), uv.y);
    float4 color = isLeft ? leftTexture.sample(linearSampler, texUv)
                          : rightTexture.sample(linearSampler, texUv);
    color.rgb = applyColorGrading(color.rgb, colorParams.brightness, colorParams.contrast, colorParams.restoreBlackPoint);

    float v = (float(gid.y) + 0.5f) / float(height);
    color = blendBackground(color, v, bgParams);

    uint eye = isLeft ? 0 : 1;
    color = applyDFW(color, texUv.x, eye, dfwParams, true);

    outTexture.write(color, gid);
}



