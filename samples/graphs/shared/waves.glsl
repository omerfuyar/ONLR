// GLSL functions of the project's own, which an ira-shader calls (DESIGN 6.8): each with a // comment just before it.

// A wave from 0 to 1 across a number, as many times as count.
float wave(float x, float count) {
  return 0.5 + 0.5 * sin(x * count * 6.28318530718);
}

float _hidden(float x) {
  return x;
}

// A shade of a colour by a number from 0 to 1.
vec4 shade(vec4 c, float amount) {
  return vec4(c.rgb * amount, c.a);
}
