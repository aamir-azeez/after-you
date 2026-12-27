shader_type spatial;
// A painters' silo: white, a finished one in its own pattern, or as much painted as `band` and `stripe` say. Everything on it
// (hoops, ladder, window, roof) shares the one mask, so the paint goes over all of it.
uniform vec3 base : source_color = vec3(0.98, 0.97, 0.94);
// The middle of its roof's edge, world space (m).
uniform vec3 centre;
uniform float radius = 3.2;
// Bands of colour round it: from and to (m under the roof, down), how far round it has gone (0 to 1) and how far it has run.
uniform vec4 band[4];
uniform vec3 band_color[4] : source_color;
// One stripe down it: its middle (m round from the front), half its width, how far down it has come (m), 0 for none.
uniform vec3 stripe;
uniform vec3 stripe_color : source_color;
// The spot in the stripe something sat on, which stays bare: m round, m down, its size (0 for none).
uniform vec3 spared;
// A finished silo's pattern (0 none, 1 stripes, 2 dots, 3 zigzag, 4 checks, 5 waves, 6 slanted), its two colours and size.
uniform int pattern = 0;
uniform vec3 one : source_color;
uniform vec3 two : source_color;
uniform float haze = 0.0;
uniform vec3 haze_color : source_color = vec3(0.2, 0.22, 0.45);
varying vec3 spot;

void vertex() { spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre; }

float runs(float x) { return pow(max(0.0, sin(x * 2.7 + sin(x * 1.3) * 2.0)), 5.0) * 0.75 + pow(max(0.0, sin(x * 5.9 + 1.0)), 8.0) * 0.35; }

float bird(vec2 p) {
	float body = length(p / vec2(0.19, 0.22)) - 1.0;
	float head = length((p - vec2(0.0, 0.25)) / vec2(0.115, 0.115)) - 1.0;
	float wing = length((vec2(abs(p.x), p.y) - vec2(0.16, 0.0)) / vec2(0.07, 0.17)) - 1.0;
	float foot = length((vec2(abs(p.x), p.y) - vec2(0.07, -0.23)) / vec2(0.055, 0.035)) - 1.0;
	return min(min(body, head), min(wing, foot));
}

vec3 daft(vec2 p) {
	float on = 0.0;
	if (pattern == 1) on = step(0.0, sin(p.x * 3.927));
	else if (pattern == 2) { vec2 q = vec2(p.x + (mod(floor(p.y / 0.9), 2.0) * 0.5), p.y) / vec2(1.0, 0.9); on = step(length(fract(q) - 0.5), 0.3); }
	else if (pattern == 3) on = step(0.5, fract(p.y / 1.5 + abs(fract(p.x / 1.68) - 0.5) * 0.9));
	else if (pattern == 4) on = mod(floor(p.x / 1.005) + floor(p.y / 1.0), 2.0);
	else if (pattern == 5) on = step(0.5, fract(p.y / 1.3 + sin(p.x * 1.9) * 0.16));
	else on = step(0.5, fract(p.y / 1.8 + p.x / 3.35));
	return mix(one, two, on);
}

void fragment() {
	float turn = atan(spot.x, spot.z);
	vec2 at = vec2(turn * radius, -spot.y);
	// Unpainted it is a shade under white, or the sun burns it out.
	vec3 color = base * vec3(0.76, 0.78, 0.83);
	if (pattern > 0) color = daft(at) * mix(0.86, 1.0, step(0.97, base.r));
	float wet = 0.0;
	for (int i = 0; i < 4; i++) {
		if (band[i].z <= 0.0) continue;
		// It goes round from the back's left side to its right, its front edge ragged and its lower edge running.
		float round_it = (turn + 3.14159) / 6.28318;
		float gone = band[i].z * 1.12 - round_it - sin(at.y * 4.0) * 0.012 - sin(at.y * 11.0) * 0.006;
		float low = band[i].y + runs(at.x + float(i) * 3.1) * band[i].w;
		float in_it = step(0.0, gone) * step(band[i].x + sin(at.x * 1.7 + float(i)) * 0.07, at.y) * step(at.y, low);
		color = mix(color, band_color[i] * mix(0.9, 1.0, step(0.95, base.r)), in_it);
		wet = max(wet, in_it);
	}
	if (stripe.z > 0.0) {
		float across = abs(at.x - stripe.x);
		float low = stripe.z + runs(at.x * 2.0) * 0.5;
		float in_it = step(across, stripe.y + sin(at.y * 5.0) * 0.02 + sin(at.y * 13.0) * 0.012) * step(at.y, low);
		if (spared.z > 0.0) in_it *= step(0.0, bird(vec2(at.x - spared.x, spared.y - at.y) / spared.z));
		color = mix(color, stripe_color, in_it);
		wet = max(wet, in_it);
	}
	ALBEDO = mix(color, haze_color, haze);
	ROUGHNESS = mix(0.8, 0.35, wet);
	SPECULAR = mix(0.2, 0.5, wet);
	EMISSION = mix(color * 0.2, haze_color * 0.35, haze);
}
