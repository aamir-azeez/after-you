shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, specular_disabled;
// The shared waterline foam (kit/waterline_foam.gd): one flat quad per cut where something meets the water,
// drawn in a single multimesh. The quad lies on the surface; its first side (x, metres) and second (z, metres)
// come from the instance's own scale. Instance colour:
//   a >= 0.5 a LINE (a deck's plank or rope cutting the surface): the quad's x runs along the cut, z is the reach
//     across it; r how much shows (it fades in as the deck sinks), g the cut's width (m), b the sway lag of the
//     run the cut is in (radians).
//   a < 0.5 a RING (a hull, a stone or a plank outline): the quad is the outline's x and z sizes plus `rim` of
//     reach on every side; r how much shows, g how round the outline is (0 a box, 1 a stadium), b the lag.
//     g from 2 up is a row of `hull_rows` (kit/hull_outline.gd): the ring then follows that real outline, whose box
//     is the quad less `rim` on each side.
// In both: a thin, broken, soft foam line hugging the cut. Nothing here reads TIME: `clock` is the world's own, so
// a held world shows the same frame, and `moving` 0 (Reduce motion) draws the foam still. `fade` scales the
// whole piece (a raft fading into fog).
uniform float clock = 0.0;
uniform float moving = 1.0;
uniform float sway_seconds = 7.0;
uniform float rim = 0.26;
uniform float fade = 1.0;
uniform sampler2D hull_rows : filter_nearest, repeat_disable;
uniform vec4 foam_color : source_color = vec4(0.96, 1.0, 0.98, 1.0);

varying vec2 plan;
varying vec4 info;
varying float seed;
varying vec2 extent;

const int BINS = 64;

// The outline's reach at bin `bin` (wrapped), in its box's own units.
float reach_at(int row, int bin) {
	vec4 t = texelFetch(hull_rows, ivec2((bin % BINS + BINS) % BINS, row), 0) * 255.0;
	return (t.r * 256.0 + t.g) / 65535.0;
}

// The outline's point (box units, from the box middle) at angle `ang`, the reach blended between its two bins.
vec2 hull_point(int row, float ang) {
	float at = ang / TAU * float(BINS);
	float f = floor(at);
	float r = mix(reach_at(row, int(f)), reach_at(row, int(f) + 1), at - f);
	return r * vec2(cos(ang), sin(ang));
}

// The outline's point at bin `bin` (box units, from the box middle).
vec2 hull_bin(int row, int bin) {
	float ang = TAU * float((bin % BINS + BINS) % BINS) / float(BINS);
	return reach_at(row, bin) * vec2(cos(ang), sin(ang));
}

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
	extent = vec2(len, reach);
	info = COLOR;
	seed = hash11(float(INSTANCE_ID) + 1.0) * 10.0;
}

void fragment() {
	bool is_ring = info.a < 0.5;
	float x = plan.x;
	float z = plan.y;
	float ends = 1.0;
	float w = max(info.g, 0.02);
	if (is_ring) {
		// Across the cut is the distance outside a rounded box; along it a coordinate that never has a seam.
		vec2 half_box = max(extent * 0.5 - vec2(rim), vec2(0.02));
		if (info.g >= 2.0) {
			// The real outline: the distance (m) to its nearest edge among the bins round the fragment's angle, outside +, inside -.
			int row = int(info.g - 1.5);
			vec2 box = half_box * 2.0;
			vec2 p = plan / box;
			float ang = atan(p.y, p.x);
			if (ang < 0.0) ang += TAU;
			int centre_bin = int(floor(ang / TAU * float(BINS)));
			float closest = 1000.0;
			vec2 from_pt = hull_bin(row, centre_bin - 6) * box;
			for (int k = -5; k <= 6; k++) {
				vec2 to_pt = hull_bin(row, centre_bin + k) * box;
				vec2 edge = to_pt - from_pt;
				float along = clamp(dot(plan - from_pt, edge) / max(dot(edge, edge), 0.000001), 0.0, 1.0);
				closest = min(closest, length(plan - from_pt - edge * along));
				from_pt = to_pt;
			}
			float inside = length(p) < length(hull_point(row, ang)) ? -1.0 : 1.0;
			z = closest * inside - 0.03;
		} else {
			float round_r = clamp(info.g, 0.0, 1.0) * min(half_box.x, half_box.y);
			vec2 q = abs(plan) - half_box + vec2(round_r);
			z = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - round_r - 0.012;
		}
		x = plan.x + plan.y * 1.3;
	} else {
		ends = 1.0 - smoothstep(w * 0.5 - 0.03, w * 0.5 + 0.03, abs(x));
	}
	float phase = TAU * clock / sway_seconds - info.b;
	float breathe = 0.5 + 0.5 * sin(phase) * moving;
	// Foam: a broken thin line that wavers a little and swells and thins with the sway, fading softly
	// over the ends of a cut.
	float waver = 0.0025 * sin(x * 13.0 + seed) + 0.0012 * sin(x * 31.0 - seed * 2.0);
	float half_wide = 0.008 + 0.005 * breathe;
	float aa = max(fwidth(z), 0.003);
	float core = 1.0 - smoothstep(half_wide - aa, half_wide + aa * 2.0, abs(z - waver));
	float broken = smoothstep(0.1, 0.55, vnoise(x * 14.0 + seed * 5.0 + clock * 0.4 * moving));
	float halo = (1.0 - smoothstep(0.0, 0.04 + 0.01 * breathe, abs(z - waver))) * 0.2;
	float foam = (core * (0.30 + 0.45 * broken) + halo) * ends;
	ALBEDO = foam_color.rgb;
	ALPHA = clamp(max(foam, 0.0) * info.r * fade, 0.0, 0.85);
}
