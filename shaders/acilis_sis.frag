#version 460 core
// Açılış filminin sonu: ışıklı sis ortadan dışa doğru dağılır, altından uygulama görünür.
// Çıktı filmin saydamlığıdır (ShaderMask, BlendMode.dstIn).
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform float uT; // 0: film, 1: uygulama
out vec4 fragColor;

float h(vec2 p) {
  p = fract(p * vec2(.1031, .1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float n(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3. - 2. * f);
  return mix(mix(h(i), h(i + vec2(1., 0.)), f.x), mix(h(i + vec2(0., 1.)), h(i + vec2(1., 1.)), f.x), f.y) - .5;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uSize - .5;
  p.y *= uSize.y / uSize.x;
  float r = length(vec2(p.x, p.y * .62));
  vec2 q = p * (1. - .22 * uT) + vec2(17.3, 41.7 - .05 * uT);
  float m = n(q * 2.6) * 1.1 + n(q * 5.3 + 7.1) * .5 + n(q * 11. + 3.7) * .18;
  float a = clamp(uT * 2.75 - .62 - r * .95 - m * .22, 0., 1.);
  a = a * a * (3. - 2. * a);
  fragColor = vec4(1. - a);
}
