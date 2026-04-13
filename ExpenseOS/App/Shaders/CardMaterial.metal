#include <metal_stdlib>
using namespace metal;

// ─── Helpers ──────────────────────────────────────────────────────────────────

/// Smooth noise in [0,1] for a given 2D seed.
static float hash2(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

/// Approximate hue→RGB (no branching). Input hue in [0,1].
static half3 hue2rgb(float h) {
    float h6 = h * 6.283185;
    return half3(
        0.5 + 0.5 * cos(h6),
        0.5 + 0.5 * cos(h6 - 2.094395),
        0.5 + 0.5 * cos(h6 - 4.188790)
    );
}

// ─── Discovery Student — Holographic Cassette ─────────────────────────────────
//
// Layered effect:
//   1. Diagonal rainbow band that drifts across the card.
//   2. Fine horizontal stripe texture (cassette magnetic tape).
//   3. Specular gloss at top edge.
//
[[ stitchable ]] half4 cardHolographic(
    float2 position,
    half4  color,
    float2 size,
    float  time
) {
    float2 uv = position / size;

    // Rainbow band: diagonal gradient that drifts with time.
    float bandPhase = uv.x * 0.65 + uv.y * 0.35 - time * 0.10;
    float band      = smoothstep(0.25, 0.50, fract(bandPhase))
                    * smoothstep(0.95, 0.70, fract(bandPhase));
    float hue       = fract(uv.x * 0.55 + uv.y * 0.35 + time * 0.07);
    half3 rainbow   = hue2rgb(hue);

    // Cassette horizontal stripe texture.
    float stripe = smoothstep(0.42, 0.50, fract(uv.y * 22.0)) * 0.055;

    // Specular gloss brightens the top quarter.
    float gloss = pow(max(0.0, 1.0 - uv.y * 3.5), 2.5) * 0.22;

    half4 result = color;
    result.rgb   = mix(result.rgb, rainbow, half(band * 0.60));
    result.rgb  -= half3(stripe);
    result.rgb  += half3(gloss);
    return clamp(result, half4(0.0), half4(1.0));
}

// ─── Amex Blue Cash — Electric Blue Metallic ──────────────────────────────────
//
// Layered effect:
//   1. Sweeping bright metallic streak (left→right, sinusoidal).
//   2. Fine anisotropic (horizontal) micro-lines for brushed feel.
//   3. Centurion ghost: concentric ellipse rings in bottom-right quadrant.
//
[[ stitchable ]] half4 cardMetallic(
    float2 position,
    half4  color,
    float2 size,
    float  time
) {
    float2 uv = position / size;

    // Metallic sweep — bright streak that oscillates horizontally.
    float sweepX  = 0.5 + 0.40 * sin(time * 0.45);
    float streak  = exp(-pow((uv.x - sweepX) * 5.8, 2.0));
    streak       *= (0.80 - uv.y * 0.50);  // fade toward bottom

    // Anisotropic micro-lines.
    float aniso = smoothstep(0.44, 0.56, fract(uv.y * 72.0)) * 0.035;

    // Centurion ghost — elliptical rings fading from bottom-right corner.
    float2 cUV  = (uv - float2(0.78, 0.68)) * float2(0.7, 1.0);
    float  cDist = length(cUV);
    float  rings = smoothstep(0.44, 0.56, fract(cDist * 9.0))
                 * smoothstep(0.55, 0.20, cDist)   // fade at center & edge
                 * 0.10;

    // Top-edge specular.
    float gloss = pow(max(0.0, 1.0 - uv.y * 4.0), 3.0) * 0.18;

    half4 result = color;
    result.rgb  += half3(streak * 0.48 + aniso + rings + gloss);
    return clamp(result, half4(0.0), half4(1.0));
}

// ─── Bilt 2.0 — Brushed Graphite ─────────────────────────────────────────────
//
// Layered effect:
//   1. Directional brushed-metal lines (per-row random brightness).
//   2. Left-to-right directional sheen (edge catch-light).
//   3. Iridescent logo spot at the "B" glyph position (center-left).
//
[[ stitchable ]] half4 cardBrushed(
    float2 position,
    half4  color,
    float2 size,
    float  time
) {
    float2 uv = position / size;

    // Brushed metal: each horizontal strip has a unique brightness.
    float row   = floor(uv.y * 140.0);
    float grain = hash2(float2(row, 3.7));
    float brush = mix(0.88, 1.0, grain);       // [0.88, 1.0] range
    float sheen = brush - 1.0 + uv.x * 0.10;  // left-to-right directional catch

    // Iridescent logo spot — circular region at Bilt "B" position.
    float2 logoUV  = uv - float2(0.20, 0.44);
    float  logoDist = length(logoUV * float2(1.6, 1.0));
    float  iridPhase = fract(logoDist * 2.8 - time * 0.09
                             + atan2(logoUV.y, logoUV.x) * 0.32);
    half3  irid     = hue2rgb(iridPhase);
    float  iridMask = smoothstep(0.22, 0.06, logoDist) * 0.38;

    // Gloss at top edge.
    float gloss = pow(max(0.0, 1.0 - uv.y * 4.2), 3.5) * 0.18;

    half4 result = color;
    result.rgb  += half3(sheen * 0.07 + gloss);
    result.rgb   = mix(result.rgb, irid * half3(0.75), half(iridMask));
    return clamp(result, half4(0.0), half4(1.0));
}
