shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, specular_disabled;
// Where a sunk rope deck's planks and ropes cut the water (kit/pieces/taut_bridge.gd set_waterline): one
// flat quad per cut, drawn in a single multimesh. The quad lies on the surface, its length along the cut
// (x, metres) and its reach across it (z, metres) taken from the instance's own scale. In it: a thin,
// broken, soft foam line hugging the cut, and a few small, thin, pointed ripples that spawn along it,
// drift off to one side and fade, the side changing with each turn of the deck's sway. Instance colour:
// r how much of the effect shows (it fades in as the deck sinks), g the cut's width (m), b the sway lag
// of the run the cut is in (radians). Nothing here reads TIME: `clock` is the world's own, so a held
// world shows the same frame, and `moving` 0 (Reduce motion) draws the foam still and no ripples.
uniform float clock = 0.0;
uniform float moving = 1.0;
uniform float sway_seconds = 7.0;
uniform vec4 foam_color : source_color = vec4(0.96, 1.0, 0.98, 1.0);
uniform vec4 ripple_color : source_color = vec4(0.84, 0.95, 0.92, 1.0);

varying vec2 plan;
varying vec4 info;
varying float seed;

float hash11(float q) { return fract(sin(q * 127.1 + 311.7) * 43758.5453); }

float vnoise(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), f);
}

void vertex() {
	float len = length(MODEL_MATRIX[0].xyz);
	float reach = length(MODEL_MATRIX[2].xyz);
	plan = VERTEX.xz * vec2(len, reach);
	info = COLOR;
	seed = hash11(float(INSTANCE_ID) + 1.0) * 10.0;
}

void fragment() {
	float x = plan.x;
	float z = plan.y;
	float w = max(info.g, 0.02);
	float phase = TAU * clock / sway_seconds - info.b;
	float breathe = 0.5 + 0.5 * sin(phase) * moving;
	// Foam: a broken thin line that wavers a little and swells and thins with the sway, fading softly
	// over the ends of the cut.
	float ends = 1.0 - smoothstep(w * 0.5 - 0.03, w * 0.5 + 0.03, abs(x));
	float waver = 0.0025 * sin(x * 13.0 + seed) + 0.0012 * sin(x * 31.0 - seed * 2.0);
	float half_wide = 0.008 + 0.005 * breathe;
	float aa = max(fwidth(z), 0.003);
	float core = 1.0 - smoothstep(half_wide - aa, half_wide + aa * 2.0, abs(z - waver));
	float broken = smoothstep(0.1, 0.55, vnoise(x * 14.0 + seed * 5.0 + clock * 0.4 * moving));
	float halo = (1.0 - smoothstep(0.0, 0.04 + 0.01 * breathe, abs(z - waver))) * 0.2;
	float foam = (core * (0.30 + 0.45 * broken) + halo) * ends;
	// Ripples: four slots, each a thin pointed lens along the cut (never a ring), born at the cut, pushed
	// off to the side the deck is moving toward, fading as it goes. A new generation every half sway.
	float ripple = 0.0;
	if (moving > 0.5) {
		float turn = sway_seconds * 0.5;
		for (int k = 0; k < 4; k++) {
			float u = clock / turn + float(k) * 0.25 + seed * 0.13;
			float cyc = floor(u);
			float ph = fract(u);
			float side = mod(cyc, 2.0) < 1.0 ? 1.0 : -1.0;
			float r1 = hash11(cyc * 3.7 + float(k) * 11.3 + seed);
			float r2 = hash11(cyc * 5.9 + float(k) * 7.1 + seed * 2.0);
			float half_len = clamp(w * 0.3, 0.04, 0.15) * (0.7 + 0.6 * r2);
			float x0 = (r1 - 0.5) * w * 0.9;
			float xr = (x - x0) / half_len;
			float inside = 1.0 - xr * xr;
			if (inside <= 0.0) continue;
			float zc = side * (0.018 + ph * 0.17) + side * 0.22 * half_len * xr * xr;
			float thick = (0.0035 + 0.006 * (1.0 - ph)) * inside;
			float line = 1.0 - smoothstep(max(thick - aa, 0.0), thick + aa * 2.0, abs(z - zc));
			float life = smoothstep(0.0, 0.18, ph) * (1.0 - smoothstep(0.45, 1.0, ph));
			ripple = max(ripple, line * life * 0.8);
		}
	}
	float a = max(foam, 0.0);
	vec3 col = foam_color.rgb;
	col = mix(col, ripple_color.rgb, clamp(ripple * 1.5, 0.0, 1.0) * (1.0 - clamp(foam * 2.0, 0.0, 1.0)));
	a = max(a, ripple * 0.3) * info.r;
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 0.85);
}
