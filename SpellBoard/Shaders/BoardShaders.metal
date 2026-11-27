#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: - 1. Liquid Aurora Tabletop Backdrop Shader

[[ stitchable ]] half4 liquidAuroraBackdrop(
    float2 position,
    half4 color,
    float2 size,
    float time
) {
  float2 uv = position / max(size, float2(1.0));
  float t = time * 0.22;

  // Flowing multi-octave organic wave field
  float w1 = sin(uv.x * 3.1 + t) * cos(uv.y * 2.4 - t * 0.8);
  float w2 = sin((uv.x * 2.2 - uv.y * 2.8) + t * 1.15);
  float w3 = cos(length(uv - float2(0.5 + 0.15 * sin(t), 0.5 + 0.12 * cos(t * 0.7))) * 5.0 - t * 1.3);
  float field = (w1 * 0.45 + w2 * 0.35 + w3 * 0.20);

  // Deep botanical emerald, ocean sapphire, and warm subtle gold caustics
  float3 baseDark = float3(0.04, 0.09, 0.13);
  float3 emerald = float3(0.08, 0.32, 0.28);
  float3 sapphire = float3(0.10, 0.22, 0.42);
  float3 causticGold = float3(0.45, 0.36, 0.18);

  float3 col = mix(baseDark, emerald, smoothstep(-0.6, 0.7, w1 * 0.6 + uv.y * 0.4));
  col = mix(col, sapphire, smoothstep(-0.4, 0.8, w2 * 0.5 + (1.0 - uv.x) * 0.35) * 0.55);

  // Subtle drifting specular caustic ribbons
  float caustic = pow(max(0.0, 1.0 - abs(field) * 2.6), 4.0);
  col += causticGold * caustic * 0.16;
  col += float3(0.16, 0.45, 0.48) * pow(max(0.0, field), 2.5) * 0.14;

  // Soft studio vignette for 3D board focus
  float dist = length((uv - 0.5) * float2(1.15, 1.0));
  col *= smoothstep(1.05, 0.25, dist * 0.75);

  return half4(half3(col), 1.0h);
}

// MARK: - 2. 3D Board Studio Lighting & Specular Sheen Shader

[[ stitchable ]] half4 boardSpecularSurface(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float tiltAmount
) {
  if (color.a <= 0.001h) {
    return color;
  }

  float2 uv = position / max(size, float2(1.0));
  float3 rgb = float3(color.rgb);

  // Directional 3D tabletop studio lighting (top-left warm key light, bottom-right subtle falloff)
  float keyLight = 1.0 + (0.5 - uv.y) * 0.12 * tiltAmount + (0.5 - uv.x) * 0.06 * tiltAmount;
  rgb *= keyLight;

  // Gentle travelling diagonal glass/lacquer specular sheen
  float sweepPos = fract(time * 0.075) * 2.4 - 0.7;
  float diag = (uv.x * 0.7 + uv.y * 0.3) - sweepPos;
  float sheen = exp(-diag * diag * 28.0) * (0.07 + 0.05 * tiltAmount);
  rgb += float3(1.0, 0.98, 0.92) * sheen;

  // Subtle edge rim highlight
  float edge = max(abs(uv.x - 0.5), abs(uv.y - 0.5)) * 2.0;
  float rim = smoothstep(0.92, 1.0, edge) * 0.08 * tiltAmount;
  rgb += float3(0.85, 0.96, 1.0) * rim;

  return half4(half3(clamp(rgb, 0.0, 1.0)), color.a);
}

// MARK: - 3. Bonus Square Crystalline Shimmer Shader

[[ stitchable ]] half4 bonusTileShimmer(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float phaseOffset
) {
  if (color.a <= 0.001h) {
    return color;
  }
  float2 uv = position / max(size, float2(1.0));
  float3 rgb = float3(color.rgb);

  // Subtle crystalline diagonal glint that pulses softly
  float wave = sin((uv.x + uv.y) * 3.8 - time * 1.6 + phaseOffset);
  float glint = pow(max(0.0, wave), 6.0) * 0.14;
  rgb += float3(1.0, 0.98, 0.94) * glint;

  // Inner subtle bevel highlight at top edge
  rgb += float3(0.10) * smoothstep(0.22, 0.0, uv.y);
  rgb -= float3(0.06) * smoothstep(0.78, 1.0, uv.y);

  return half4(half3(clamp(rgb, 0.0, 1.0)), color.a);
}

// MARK: - 4. Procedural Maple Wood-Grain & Specular Sheen Tile Shader

[[ stitchable ]] half4 woodenTileShader(
    float2 position,
    half4 color,
    float2 size,
    float seed
) {
  if (color.a <= 0.001h) {
    return color;
  }
  float2 uv = position / max(size, float2(1.0));
  float3 rgb = float3(color.rgb);

  // Organic maple grain fibers warped slightly per tile seed
  float warp = sin(uv.x * 5.2 + seed * 6.28) * 0.18 + cos(uv.y * 3.1 - seed * 3.7) * 0.08;
  float grain = sin((uv.y * 18.0 + warp * 9.0) + seed * 12.0);
  float fineGrain = sin((uv.y * 42.0 + uv.x * 4.0) + seed * 19.0);
  float woodPattern = (grain * 0.65 + fineGrain * 0.35) * 0.028;

  // Warm wood tone variation (only subtly tint light tile body, preserve crisp dark ink)
  float luma = dot(rgb, float3(0.299, 0.587, 0.114));
  float bodyMask = smoothstep(0.35, 0.72, luma);
  rgb += float3(woodPattern, woodPattern * 0.85, woodPattern * 0.55) * bodyMask;

  // Soft top-left 3D satin specular highlight
  float highlight = exp(-length((uv - float2(0.25, 0.22)) * 2.2) * 1.8) * 0.07 * bodyMask;
  rgb += float3(1.0, 0.99, 0.95) * highlight;

  return half4(half3(clamp(rgb, 0.0, 1.0)), color.a);
}
