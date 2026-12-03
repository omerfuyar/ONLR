// A shape's place as its colour: red goes with uv's x, green with its y (DESIGN 10).
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return vec4(uv, 0.0, 1.0);
}
