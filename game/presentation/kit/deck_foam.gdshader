shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, specular_disabled;
// Where a sunk rope deck's planks and ropes cut the water (kit/pieces/taut_bridge.gd set_waterline): one
// flat quad per cut, drawn in a single multimesh. The quad lies on the surface, its length along the cut
// (x, metres) and its reach across it (z, metres) taken from the instance's own scale. In it: a thin,
// broken, soft foam line hugging the cut. Instance colour:
// r how much of the effect shows (it fades in as the deck sinks), g the cut's width (m), b the sway lag
// of the run the cut is in (radians). Nothing here reads TIME: `clock` is the world's own, so a held
// world shows the same frame, and `moving` 0 (Reduce motion) draws the foam still.
uniform float clock = 0.0;
uniform float moving = 1.0;
uniform float sway_seconds = 7.0;
uniform vec4 foam_color : source_color = vec4(0.96, 1.0, 0.98, 1.0);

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
	ALBEDO = foam_color.rgb;
	ALPHA = clamp(max(foam, 0.0) * info.r, 0.0, 0.85);
}
