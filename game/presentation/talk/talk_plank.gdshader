shader_type canvas_item;
// One wooden plank: a hand-cut outline, long grain that bends round two knots, a lit top edge and a darker foot.
uniform vec2 size_px = vec2(400.0, 120.0);
uniform vec4 wood : source_color;
uniform vec4 grain : source_color;
uniform vec4 shine : source_color;
uniform float radius = 18.0;
uniform float seed = 1.0;
uniform float pad = 24.0;
uniform bool shadow = false;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float box(vec2 p, vec2 half_size, float r) { vec2 q = abs(p) - half_size + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

void fragment() {
	vec2 p = UV * (size_px + 2.0 * pad) - pad;
	float wob = (noise(vec2(p.x * 0.018 + seed * 7.0, p.y * 0.05)) - 0.5) * 4.6 + (noise(p * 0.11 + seed) - 0.5) * 1.1;
	float d = box(p - size_px * 0.5, size_px * 0.5, radius) + wob;
	if (shadow) {
		COLOR = vec4(0.03, 0.08, 0.07, 0.34 * (1.0 - smoothstep(-6.0, 16.0, d)));
	} else {
		float warp = (noise(vec2(p.x * 0.006 + seed, p.y * 0.022)) - 0.5) * 26.0 + (noise(vec2(p.x * 0.021, p.y * 0.05 + seed)) - 0.5) * 7.0;
		float knot = 0.0;
		for (int k = 0; k < 2; k++) {
			vec2 at = vec2(size_px.x * (k == 0 ? 0.11 + 0.1 * hash(vec2(seed, 1.0)) : 0.74 + 0.16 * hash(vec2(seed, 2.0))), size_px.y * (k == 0 ? 0.8 : 0.24));
			vec2 o = (p - at) * vec2(0.34, 1.0);
			float r = length(o);
			warp += sign(o.y) * 11.0 * exp(-r * r / 340.0);
			knot = max(knot, (1.0 - smoothstep(3.0, 6.5, r)) * 0.9 + (1.0 - smoothstep(0.6, 2.2, abs(r - 10.0))) * 0.35);
		}
		float y = p.y + warp;
		float ring = fract(y / 13.0 + noise(vec2(y * 0.06, seed)) * 1.7);
		float line = smoothstep(0.0, 0.12, ring) * (1.0 - smoothstep(0.16, 0.46, ring));
		line *= 0.35 + 0.65 * noise(vec2(p.x * 0.009 + seed * 3.0, floor(y / 13.0)));
		float fibre = noise(vec2(p.x * 0.05, y * 0.85)) - 0.5;
		vec3 c = wood.rgb * (1.0 + (noise(vec2(p.x * 0.004, y * 0.045)) - 0.5) * 0.2 + fibre * 0.07);
		c = mix(c, grain.rgb, clamp(line * 0.62 + knot, 0.0, 1.0));
		float top = (1.0 - smoothstep(1.0, 5.0, -d)) * smoothstep(size_px.y * 0.6, 0.0, p.y);
		float foot = smoothstep(size_px.y - 10.0, size_px.y - 5.0, p.y + wob);
		c = mix(c, shine.rgb, top * 0.55);
		c = mix(c, grain.rgb * 0.72, foot * 0.85);
		c *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, 34.0, min(p.x, size_px.x - p.x)));
		float aa = max(fwidth(d), 0.8);
		COLOR = vec4(c, 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d));
	}
}
