#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uSourceSize;
uniform sampler2D uTexture;

out vec4 fragColor;

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 srcSize = max(uSourceSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;

  // Snap sample to source texel center for crisp handheld pixel edges.
  vec2 texelPos = uv * srcSize;
  vec2 snappedUv = (floor(texelPos) + 0.5) / srcSize;
  vec3 color = texture(uTexture, clamp(snappedUv, 0.0, 1.0)).rgb;

  // Position within the source LCD pixel cell [0, 1).
  vec2 cell = fract(texelPos);

  // Darken horizontal and vertical inter-pixel grid gaps.
  float gridX = smoothstep(0.0, 0.12, cell.x) * smoothstep(1.0, 0.88, cell.x);
  float gridY = smoothstep(0.0, 0.12, cell.y) * smoothstep(1.0, 0.88, cell.y);
  float gridFactor = mix(0.76, 1.0, gridX * gridY);

  // Retro handheld RGB subpixel stripe tint within each pixel cell.
  vec3 subpixel = vec3(1.0);
  if (cell.x < 0.3333333) {
    subpixel = vec3(1.06, 0.95, 0.95);
  } else if (cell.x < 0.6666667) {
    subpixel = vec3(0.95, 1.06, 0.95);
  } else {
    subpixel = vec3(0.95, 0.95, 1.06);
  }
  color *= mix(vec3(1.0), subpixel, 0.45);
  color *= gridFactor;

  // Slight reflective LCD gamma/lift feel.
  color = mix(color, pow(clamp(color, 0.0, 1.0), vec3(0.96)), 0.35);

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
