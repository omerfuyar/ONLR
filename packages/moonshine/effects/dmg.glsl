// Four colours by brightness, as the first Game Boy shows, from moonshine's dmg by Matthias Richter (MIT, library/LICENSE.txt).
extern vec3 darkest;  // color, default 0.059 0.22 0.059: the darkest quarter
extern vec3 dark;     // color, default 0.188 0.384 0.188
extern vec3 light;    // color, default 0.545 0.675 0.059
extern vec3 lightest; // color, default 0.608 0.737 0.059: the brightest quarter

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(tex, uv);
  float avg = (c.r + c.g + c.b) / 3.0;
  vec3 shade = avg < 0.25 ? darkest : avg < 0.5 ? dark : avg < 0.75 ? light : lightest;
  return vec4(shade, c.a) * color;
}
