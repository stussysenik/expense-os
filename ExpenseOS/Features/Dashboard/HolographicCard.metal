#include <metal_stdlib>
using namespace metal;

// Maps a hue in 0...1 to an RGB triple (no saturation/value controls — pure spectrum).
// Used to give the foil its iridescent rainbow sweep.
static half3 hue2rgb(float h) {
    float r = abs(h * 6.0 - 3.0) - 1.0;
    float g = 2.0 - abs(h * 6.0 - 2.0);
    float b = 2.0 - abs(h * 6.0 - 4.0);
    return half3(clamp(float3(r, g, b), 0.0, 1.0));
}

/// Holographic foil overlay, à la a metallic credit card catching the light.
///
/// Applied as a `.colorEffect` on a clipped white layer, then composited over the
/// card's base gradient. The pattern is a diagonal iridescent sweep whose phase is
/// driven by `time` (slow drift) and `tilt` (device attitude), plus a sharp
/// specular band — the "glint" — that tracks the tilt so the card feels physical.
///
/// - position: pixel position in the layer's coordinate space (points).
/// - color:    source pixel (white opaque); only its alpha is used, to stay clipped.
/// - size:     layer size in points, so we can normalise `position`.
/// - time:     seconds, monotonically increasing — animates the drift.
/// - tilt:     device roll/pitch normalised to roughly -1...1.
[[ stitchable ]] half4 holographicFoil(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float2 tilt
) {
    float2 uv = position / size;

    // Diagonal coordinate; tilt shifts where the sheen sits, time drifts it slowly.
    float sweep = uv.x + uv.y;
    float phase = sweep * 3.0 + time * 0.35 + tilt.x * 1.5 - tilt.y * 0.8;

    // Iridescent rainbow cycling along the diagonal.
    half3 rainbow = hue2rgb(fract(phase * 0.5));

    // A tight specular band that reads as a moving highlight.
    float band = pow(max(0.0, sin(phase * 3.14159)), 8.0);

    half3 foil = rainbow * 0.55h + half3(half(band));

    // Premultiply by incoming alpha so the effect stays inside the clipped card shape.
    return half4(foil * color.a, color.a);
}
