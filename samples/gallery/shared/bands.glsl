// GLSL functions of the gallery's own, which its ira-shaders call (DESIGN 6.8): each with a // comment just before it.

// The bands that run down a picture: a wave of the height y, moved by the seconds t.
float bands(float y, float t) {
  return sin(y * 10.0 - t * 4.0);
}
