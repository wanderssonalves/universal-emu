#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uSourceSize;
uniform sampler2D uTexture;

out vec4 fragColor;

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 srcSize = max(uSourceSize, vec2(1.0));
  vec2 uv = clamp(FlutterFragCoord().xy / safeSize, vec2(0.0), vec2(1.0));

  // Integer prescale factor for sharp-bilinear upsampling.
  vec2 scale = max(floor(safeSize / srcSize), vec2(1.0));

  vec2 texel = uv * srcSize;
  vec2 texelFloored = floor(texel);
  vec2 s = fract(texel);

  vec2 regionRange = 0.5 - 0.5 / scale;
  vec2 centerDist = s - 0.5;
  vec2 f = (centerDist - clamp(centerDist, -regionRange, regionRange)) * scale + 0.5;

  vec2 sampleUv = clamp((texelFloored + f) / srcSize, vec2(0.0), vec2(1.0));
  fragColor = texture(uTexture, sampleUv);
}
