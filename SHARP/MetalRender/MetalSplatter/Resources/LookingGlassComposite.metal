#include <metal_stdlib>
using namespace metal;

// Indices into the `params` buffer built in LookingGlassRenderer.composite(). pitch/tilt are
// already fully pre-computed there (screen size/DPI/slope folded in), matching gauslkg.html's
// setShaderValues(); this shader only does the per-pixel view-index math.
constant int kPitch  = 0;
constant int kTilt   = 1;
constant int kCenter = 2;
constant int kInvView = 3;
constant int kSubp   = 4;
constant int kTilesX = 5;
constant int kTilesY = 6;

// Maps a screen-space UV plus a fractional view index (z, 0...1) to the corresponding pixel of
// the quilt texture. Views are laid out row-major (x fastest) within the tilesX x tilesY grid,
// each view holding a full [0,1]x[0,1] copy of the screen-space image in its own cell. View 0 is
// the top-right cell of each row, sweeping left as the index increases — the standard Looking
// Glass quilt convention (confirmed against a real device) — must match the tile placement in
// LookingGlassRenderer.renderQuilt(). Column math otherwise ported from gauslkg.html's texArr().
static float2 quiltUV(float2 uv, float z, float tilesX, float tilesY) {
    float index = floor(z * tilesX * tilesY);
    float col = (tilesX - 1.0) - fmod(index, tilesX);
    float x = (col + uv.x) / tilesX;
    float y = (floor(index / tilesX) + uv.y) / tilesY;
    return float2(x, y);
}

// Combines a multi-view quilt texture into a single lenticular-interleaved image for a Looking
// Glass display. Ported from gauslkg.html's FragmentShaderCode (the CellPatternMode/subpixelCells
// sub-pixel offset correction is omitted, since that data isn't available via Looking Glass
// Bridge's calibration API).
kernel void lookingGlassComposite(texture2d<float, access::sample> quiltTexture [[texture(0)]],
                                   texture2d<float, access::write> outTexture [[texture(1)]],
                                   constant float *params [[buffer(0)]],
                                   uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) {
        return;
    }

    constexpr sampler quiltSampler(coord::normalized, address::clamp_to_edge, filter::linear);

    float pitch = params[kPitch];
    float tilt = params[kTilt];
    float center = params[kCenter];
    float invView = params[kInvView];
    float subp = params[kSubp];
    float tilesX = params[kTilesX];
    float tilesY = params[kTilesY];

    float2 uv = (float2(gid) + 0.5) / float2(outTexture.get_width(), outTexture.get_height());

    float4 rgb[3];
    for (int i = 0; i < 3; i++) {
        float z = (uv.x + float(i) * subp + uv.y * tilt) * pitch - center;
        z = fmod(z + ceil(abs(z)), 1.0);
        z = (1.0 - invView) * z + invView * (1.0 - z);
        rgb[i] = quiltTexture.sample(quiltSampler, quiltUV(uv, z, tilesX, tilesY));
    }

    outTexture.write(float4(rgb[0].r, rgb[1].g, rgb[2].b, 1.0), gid);
}
