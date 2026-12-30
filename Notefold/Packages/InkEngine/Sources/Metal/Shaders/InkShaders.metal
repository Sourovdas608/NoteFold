#include <metal_stdlib>
using namespace metal;

// Notefold Phase 3 Metal 3 Ink Pipeline Shaders
// Supports: SDF anti-aliasing, Barrel Roll ribbon shading, highlighter multiply/screen tint,
// and render-time Smart Paper Inversion (NEVER mutates stored vector stroke colors).

struct StrokeVertex {
    float2 position [[attribute(0)]];
    float4 color    [[attribute(1)]];
    float  edgeDist [[attribute(2)]]; // [-1, 1] signed cross-stroke coordinate for SDF AA
    float  pressure [[attribute(3)]];
    float  flags    [[attribute(4)]]; // bit 0: highlighter, bit 1: graphite grain, bit 2: neon glow
};

struct InkUniforms {
    float4x4 viewProjection;
    float    darkPaperEnabled; // 0.0 light, 1.0 Smart Paper Inversion
    float    time;
    float    pixelScale;
    float    padding;
};

struct RasterData {
    float4 position [[position]];
    float4 color;
    float  edgeDist;
    float  pressure;
    float  flags;
    float2 worldPos;
};

static inline float luminance(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

static inline float paperGrainNoise(float2 p) {
    return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453);
}

static inline float4 smartInvertColor(float4 c, bool isHighlighter) {
    if (isHighlighter) {
        // Hue-preserving translucent warm/teal overlay for Dark Paper mode
        return float4(c.rgb * float3(0.85, 0.80, 0.75), clamp(c.a, 0.35, 0.45));
    }
    float lum = luminance(c.rgb);
    if (lum < 0.08) {
        return float4(0.945, 0.961, 0.976, c.a); // #F1F5F9
    } else if (lum < 0.25 && c.b > c.r + 0.12) {
        return float4(0.576, 0.773, 0.992, c.a); // #93C5FD
    } else if (lum < 0.25 && c.g > c.r + 0.10) {
        return float4(0.490, 0.827, 0.988, c.a); // #7DD3FC
    } else if (lum < 0.25) {
        return float4(min(float3(1.0), c.rgb + float3(0.45, 0.42, 0.42)), c.a);
    }
    return c;
}

vertex RasterData ink_vertex_main(
    StrokeVertex in [[stage_in]],
    constant InkUniforms& uniforms [[buffer(1)]]
) {
    RasterData out;
    out.position = uniforms.viewProjection * float4(in.position, 0.0, 1.0);
    out.color = in.color;
    out.edgeDist = in.edgeDist;
    out.pressure = in.pressure;
    out.flags = in.flags;
    out.worldPos = in.position;
    return out;
}

fragment float4 ink_fragment_main(
    RasterData in [[stage_in]],
    constant InkUniforms& uniforms [[buffer(1)]]
) {
    int f = int(in.flags + 0.5);
    bool isHighlighter = (f & 1) != 0;
    bool isGraphite    = (f & 2) != 0;
    bool isNeon        = (f & 4) != 0;

    float4 col = (uniforms.darkPaperEnabled > 0.5)
        ? smartInvertColor(in.color, isHighlighter)
        : in.color;

    float dist = abs(in.edgeDist);
    float aaWidth = max(0.06, 1.2 / max(uniforms.pixelScale, 1.0));
    float alpha = 1.0 - smoothstep(1.0 - aaWidth, 1.0, dist);

    if (isGraphite) {
        float grain = paperGrainNoise(floor(in.worldPos * 2.0));
        float density = clamp(0.45 + in.pressure * 0.55, 0.25, 1.0);
        alpha *= smoothstep(0.18, 0.88, grain * 0.65 + density * 0.65);
    } else if (isNeon) {
        float glow = exp(-dist * dist * 3.5);
        col.rgb = mix(col.rgb, float3(1.0), smoothstep(0.4, 0.0, dist) * 0.55);
        alpha = max(alpha, glow * 0.72);
    }

    return float4(col.rgb, col.a * alpha);
}
