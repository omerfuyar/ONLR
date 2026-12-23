// Rays of light from a point, through what is bright, from moonshine's godsray by Matthias Richter (MIT, library/LICENSE.txt).
extern number exposure; // 0 to 1, default 0.25: how bright the rays are
extern number decay;    // 0 to 1, default 0.95: how fast they fade
extern number density;  // 0 to 1, default 0.15: how long they are
extern number weight;   // 0 to 1, default 0.5: how much each step adds
extern vec2 source;     // default 0.5 0.5: where the light is, from 0 to 1 across and down
extern number samples;  // 1 to 100, default 70: the steps of each ray

// The mean of colours counts each by its alpha, so what is transparent darkens none: they are multiplied by it, and divided after.
vec4 whole(vec4 c) {
  return vec4(c.rgb * c.a, c.a);
}

vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = whole(Texel(tex, uv));
  vec2 offset = (uv - source) * density / samples;
  float illumination = decay;
  vec3 rays = vec3(0.0);
  for (int i = 0; i < 100; i++) {
    if (float(i) >= samples) {
      break;
    }
    uv -= offset;
    rays += whole(Texel(tex, uv)).rgb * illumination * weight;
    illumination *= decay;
  }
  return straight(vec4(rays * exposure + c.rgb, c.a)) * color;
}
