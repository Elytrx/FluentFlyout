#include <metal_stdlib>
using namespace metal;

// Match ArtworkUniforms in ArtworkWallpaper.swift.
struct ArtworkUniforms {
    float4 primary;
    float4 secondary;
    float2 viewport;
    float phase;
    float movement;
    uint mesh;
    uint warpCount;
};

// Match ArtworkWarp in ArtworkMotionRegions.swift.
struct ArtworkWarp {
    float2 center;
    float2 inverseReach;
    float2 shift;
    float coreSquared;
    uint mask;
};

struct WallpaperVertex {
    float4 position [[position]];
    float2 uv;
};

vertex WallpaperVertex wallpaperVertex(uint index [[vertex_id]]) {
    float2 clip = float2(index == 1 ? 3.0 : -1.0, index == 2 ? 3.0 : -1.0);
    return {float4(clip, 0.0, 1.0), float2(clip.x * 0.5 + 0.5, 0.5 - clip.y * 0.5)};
}

static float luminance(float3 rgb) {
    return dot(rgb, float3(0.2126, 0.7152, 0.0722));
}

static float chroma(float3 rgb) {
    return max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b));
}

static float3 grade(float3 rgb, constant ArtworkUniforms &frame) {
    if (frame.primary.a + frame.secondary.a == 0.0) {
        return rgb;
    }
    float warmth = smoothstep(-0.32, 0.29, rgb.r - rgb.b + 0.20 * (rgb.r - rgb.g));
    float4 first = frame.primary.a > 0.0 ? frame.primary : frame.secondary;
    float4 second = frame.secondary.a > 0.0 ? frame.secondary : first;
    float3 paint = mix(first.rgb, second.rgb, warmth);
    float paintLight = luminance(paint);
    float ink = chroma(rgb);
    float value = luminance(rgb) * (0.84 + paintLight * 0.27);
    float3 recolored = saturate(value + (paint - paintLight) * (0.59 + 0.50 * ink));
    // Keep highlights and shadows in the artwork when adding a custom palette.
    return mix(rgb, recolored, 0.89 * smoothstep(0.035, 0.41, ink));
}

static float2 meshOffset(float2 uv, float time, float strength) {
    float2 inset = smoothstep(float2(0.0), float2(0.10), uv)
        * (1.0 - smoothstep(float2(0.90), float2(1.0), uv));
    float mesh = smoothstep(0.18, 0.62, uv.y) * inset.x * inset.y;
    float crest = sin(uv.x * 11.0 + uv.y * 5.0 - time * 3.0);
    return float2(0.022 * sin(uv.y * 9.0 + time * 2.0), 0.053 * crest) * mesh * strength;
}

static float skyMask(float3 rgb) {
    float blue = smoothstep(0.005, 0.085, rgb.b - rgb.g) * smoothstep(0.16, 0.36, rgb.b);
    float cloud = smoothstep(0.38, 0.67, luminance(rgb)) * (1.0 - smoothstep(0.12, 0.32, chroma(rgb)));
    return max(blue, cloud);
}

static float inkCloudMask(float3 rgb) {
    return smoothstep(0.01, 0.14, rgb.r - rgb.b) * smoothstep(0.18, 0.40, luminance(rgb));
}

fragment half4 wallpaperFragment(WallpaperVertex vertexIn [[stage_in]],
                                texture2d<float> image [[texture(0)]],
                                constant ArtworkUniforms &frame [[buffer(0)]],
                                constant ArtworkWarp *warps [[buffer(1)]]) {
    constexpr sampler artworkSampler(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float aspect = float(image.get_width()) / float(image.get_height());
    float ratio = (frame.viewport.x / frame.viewport.y) / aspect;
    float2 fill = float2(min(1.0, ratio), min(1.0, 1.0 / ratio));
    float2 uv = (vertexIn.uv - 0.5) * fill + 0.5;
    // Use the same texture detail on both sides of each motion boundary.
    gradient2d detail(dfdx(uv), dfdy(uv));
    float2 position = uv;
    float brightness = 1.0;
    if (frame.mesh != 0) {
        float response = clamp(frame.movement, -1.65, 2.0);
        position += meshOffset(uv, frame.phase, 1.0 + response * 0.32);
        float shimmer = 0.5 + 0.5 * sin(frame.phase * 3.0 - uv.x * 10.0);
        brightness += smoothstep(0.2, 1.0, uv.y) * (0.15 * shimmer + 0.06 * response);
    }
    float3 rgb = image.sample(artworkSampler, position, detail).rgb * brightness;
    if (frame.warpCount > 0) {
        float2 displacement = float2(0.0);
        float total = 0.0;
        float largest = 0.0;
        uint mask = 0;
        for (uint i = 0; i < frame.warpCount; ++i) {
            constant ArtworkWarp &warp = warps[i];
            float2 relative = (uv - warp.center) * warp.inverseReach;
            float squared = dot(relative, relative);
            if (squared >= 1.0) { continue; }
            float coverage = 1.0 - smoothstep(warp.coreSquared, 1.0, squared);
            displacement += warp.shift * coverage;
            total += coverage;
            if (coverage > largest) {
                largest = coverage;
                mask = warp.mask;
            }
        }
        if (any(displacement != 0.0)) {
            float2 edge = smoothstep(float2(0.0), float2(0.065), min(uv, 1.0 - uv));
            float2 samplePosition = uv + displacement * edge / max(1.0, total);
            float3 moved = image.sample(artworkSampler, samplePosition, detail).rgb;
            float matching = 1.0;
            if (mask == 1) {
                // Blue sky and cream clouds can move while grass and trees remain anchored.
                matching = min(skyMask(rgb), skyMask(moved));
            } else if (mask == 2) {
                // Include both sides of a cloud edge while keeping the teal causeway anchored.
                matching = max(inkCloudMask(rgb), inkCloudMask(moved));
            }
            rgb = mix(rgb, moved, matching);
        }
    }
    return half4(half3(saturate(grade(rgb, frame))), 1.0h);
}
