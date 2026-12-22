// Darkens the edges, from moonshine's vignette by Matthias Richter (MIT, library/LICENSE.txt).
extern number radius;   // 0 to 2, default 0.8: where the darkening starts, from the middle
extern number softness; // 0 to 1, default 0.5: how softly it starts
extern number opacity;  // 0 to 1, default 0.5: how dark the edges get
extern vec4 tint;       // color, default 0 0 0 1: the edges' colour

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  float aspect = love_ScreenSize.x / love_ScreenSize.y;
  aspect = max(aspect, 1.0 / aspect);
  float v = 1.0 - smoothstep(radius, radius - softness, length((uv - vec2(0.5)) * aspect));
  vec4 c = straight(Texel(tex, uv));
  return vec4(mix(c.rgb, tint.rgb, v * opacity), c.a) * color;
}
