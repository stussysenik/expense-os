#include <metal_stdlib>
using namespace metal;

// Frosted glass distortion shader
// Applies a subtle chromatic aberration and noise-based distortion
[[ stitchable ]] half4 liquidGlass(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float intensity
) {
    // Normalize coordinates
    float2 uv = position / size;

    // Subtle noise-based distortion
    float noise = fract(sin(dot(uv * 100.0, float2(12.9898, 78.233))) * 43758.5453);
    float grain = (noise - 0.5) * 0.02 * intensity;

    // Chromatic aberration at edges
    float2 center = float2(0.5, 0.5);
    float dist = distance(uv, center);
    float aberration = dist * 0.005 * intensity;

    // Slight color shift
    half4 result = color;
    result.r += half(grain + aberration);
    result.g += half(grain);
    result.b += half(grain - aberration);

    // Add subtle specular highlight
    float specular = pow(max(0.0, 1.0 - dist * 1.8), 4.0) * 0.15 * intensity;
    result.rgb += half3(specular);

    // Ensure valid range
    result = clamp(result, half4(0.0), half4(1.0));

    return result;
}

// Frosted blur grain overlay
[[ stitchable ]] half4 frostGrain(
    float2 position,
    half4 color,
    float2 size,
    float seed
) {
    float2 uv = position / size;
    float noise = fract(sin(dot(uv * 200.0 + seed, float2(12.9898, 78.233))) * 43758.5453);
    float grain = (noise - 0.5) * 0.03;

    half4 result = color;
    result.rgb += half3(grain);
    return clamp(result, half4(0.0), half4(1.0));
}
