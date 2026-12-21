#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform sampler2D uTexture;

out vec4 fragColor;

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = clamp(fragCoord / safeSize, vec2(0.0), vec2(1.0));

  // Subtle CRT barrel curvature.
  vec2 centered = uv * 2.0 - 1.0;
  vec2 offset = centered.yx / 5.5;
  vec2 curved = centered + centered * offset * offset;
  vec2 curvedUv = curved * 0.5 + 0.5;

  float inBounds = step(0.0, curvedUv.x) * step(curvedUv.x, 1.0) *
                   step(0.0, curvedUv.y) * step(curvedUv.y, 1.0);
  vec2 clampedUv = clamp(curvedUv, 0.0, 1.0);

  // Subtle horizontal phosphor convergence offset.
  vec2 chromaShift = vec2(0.0009, 0.0);
  float r = texture(uTexture, clamp(clampedUv + chromaShift, 0.0, 1.0)).r;
  float g = texture(uTexture, clampedUv).g;
  float b = texture(uTexture, clamp(clampedUv - chromaShift, 0.0, 1.0)).b;
  vec3 color = vec3(r, g, b);

  // Smooth CRT scanlines with subtle temporal shimmer.
  float scanPhase = clampedUv.y * safeSize.y * 1.5707963;
  float scanline = 0.88 + 0.12 * sin(scanPhase);
  float flicker = 0.992 + 0.008 * sin(uTime * 12.0);
  color *= scanline * flicker;

  // Subtle phosphor aperture grille tint (HiDPI-safe logical fragCoord).
  float triad = mod(floor(fragCoord.x), 3.0);
  vec3 phosphorMask = vec3(0.96);
  if (triad < 0.5) {
    phosphorMask = vec3(1.05, 0.95, 0.97);
  } else if (triad < 1.5) {
    phosphorMask = vec3(0.95, 1.05, 0.96);
  } else {
    phosphorMask = vec3(0.96, 0.96, 1.06);
  }
  color *= mix(vec3(1.0), phosphorMask, 0.35);

  // Soft CRT bezel vignette (strict edge0 < edge1 for Impeller/SPIR-V).
  float vignette = 1.0 - smoothstep(0.35, 1.35, dot(curved, curved));
  color *= mix(0.72, 1.04, vignette);

  fragColor = vec4(clamp(color, 0.0, 1.0) * inBounds, 1.0);
}
