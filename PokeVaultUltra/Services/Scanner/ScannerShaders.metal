#include <metal_stdlib>
using namespace metal;

struct QualityStats {
    atomic_uint laplacianSum;
    atomic_uint glarePixels;
    atomic_uint totalPixels;
};

struct HomographyUniforms {
    float3x3 inverseHomography;
};

/// Shader 1: Zero-Copy Inverse Homography Perspective Warp (512x712 card target)
kernel void perspective_warp_kernel(
    texture2d<half, access::sample> inTexture [[texture(0)]],
    texture2d<half, access::write> outTexture [[texture(1)]],
    constant HomographyUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) {
        return;
    }
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float u = (float(gid.x) + 0.5f) / float(outTexture.get_width());
    float v = (float(gid.y) + 0.5f) / float(outTexture.get_height());

    float3 src = uniforms.inverseHomography * float3(u, v, 1.0f);
    float w = max(src.z, 1e-5f);
    float2 uv = float2(src.x / w, src.y / w);

    half4 color = inTexture.sample(s, uv);
    outTexture.write(color, gid);
}

/// Shader 2: Single-Pass Quality Gate (Laplacian Sharpness + Specular Glare Ratio)
kernel void quality_gate_kernel(
    texture2d<half, access::read> inTexture [[texture(0)]],
    device QualityStats &stats [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = inTexture.get_width();
    uint height = inTexture.get_height();
    // Subsample every 2nd pixel for ultra-low GPU budget (< 0.4ms on A18/A20 Pro)
    uint x = gid.x * 2 + 1;
    uint y = gid.y * 2 + 1;
    if (x + 1 >= width || y + 1 >= height) {
        return;
    }

    half4 c = inTexture.read(uint2(x, y));
    half4 u = inTexture.read(uint2(x, y - 1));
    half4 d = inTexture.read(uint2(x, y + 1));
    half4 l = inTexture.read(uint2(x - 1, y));
    half4 r = inTexture.read(uint2(x + 1, y));

    half lumC = dot(c.rgb, half3(0.299h, 0.587h, 0.114h));
    half lumU = dot(u.rgb, half3(0.299h, 0.587h, 0.114h));
    half lumD = dot(d.rgb, half3(0.299h, 0.587h, 0.114h));
    half lumL = dot(l.rgb, half3(0.299h, 0.587h, 0.114h));
    half lumR = dot(r.rgb, half3(0.299h, 0.587h, 0.114h));

    float lap = fabs(float(lumU + lumD + lumL + lumR - 4.0h * lumC));
    uint lapFixed = uint(clamp(lap * 1000.0f, 0.0f, 65535.0f));
    atomic_fetch_add_explicit(&stats.laplacianSum, lapFixed, memory_order_relaxed);
    atomic_fetch_add_explicit(&stats.totalPixels, 1u, memory_order_relaxed);

    // Specular glare detection: high luminance + low saturation (sleeve/toploader reflection)
    half maxC = max(c.r, max(c.g, c.b));
    half minC = min(c.r, min(c.g, c.b));
    half sat = (maxC > 0.001h) ? ((maxC - minC) / maxC) : 0.0h;
    if (lumC > 0.94h && sat < 0.14h) {
        atomic_fetch_add_explicit(&stats.glarePixels, 1u, memory_order_relaxed);
    }
}

/// Shader 3: Local Specular Glare Suppression + Soft Tone Mapping for Sleeves/Holos
kernel void glare_suppression_kernel(
    texture2d<half, access::read> inTexture [[texture(0)]],
    texture2d<half, access::write> outTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) {
        return;
    }
    half4 c = inTexture.read(gid);
    half lum = dot(c.rgb, half3(0.299h, 0.587h, 0.114h));
    half maxC = max(c.r, max(c.g, c.b));
    half minC = min(c.r, min(c.g, c.b));
    half sat = (maxC > 0.001h) ? ((maxC - minC) / maxC) : 0.0h;

    half3 rgb = c.rgb;
    if (lum > 0.88h && sat < 0.18h) {
        // Compress blown-out specular highlights while preserving dark ink contrast
        half compress = 0.82h + (lum - 0.88h) * 0.35h;
        rgb *= (compress / max(lum, 0.001h));
    } else {
        // Subtle S-curve contrast boost for crisp card text
        rgb = clamp((rgb - 0.5h) * 1.12h + 0.5h, 0.0h, 1.0h);
    }
    outTexture.write(half4(rgb, c.a), gid);
}
