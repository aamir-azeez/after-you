shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;
#include "res://presentation/kit/hose_pulse.gdshaderinc"
// A hose run's body (kit/hose_run.gd): chunky dark stave pipe with iron bands, one mesh a run.
// It draws in the see-through pass after the fog sheet (render_priority 1), so the fog does not
// wash it out; it fades out where it dips under the water.
// Vertex data:
//   COLOR.rgb  the wood, moss and iron, already worked out per vertex (linear)
//   COLOR.a    1 on the pipe (it may glow), 0 on its stakes
//   UV.x       metres along the pipe, running toward where it leads
//   UV.y       the way round, 0 to 1 (eight staves)
//   UV2.x      10 in a glass window (a sight glass with bubbles in it), plus the run's share of the pulse cycle
//   UV2.y      how strongly the pipe glows (0 to 1.2): the run's own clue strength
// Something seeps through the cracks between the staves, a bright pulse runs the length of
// the pipe, and the sight glasses show bubbles drifting along. Nothing here reads TIME:
// `clock` is the world's (fog_marsh_world.gd), so a held world and Reduce motion show the
// same still pipe. No screen, depth or texture reads.

uniform float clock = 0.0;
// How much of the run's own strength shows: the level raises it stage by stage (fog_marsh_world.gd).
uniform float gain = 1.0;
uniform vec3 glow_color : source_color = vec3(0.62, 0.86, 0.48);

varying float v_height;

float hash12(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

// One layer of drifting bubbles: a fat disk in some of the cells, moving with the flow.
float bubbles(vec2 p, float layer) {
	vec2 q = p * vec2(1.0 + 0.37 * layer, 1.0) + vec2(layer * 7.3, layer * 3.1);
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = hash12(id + layer);
	vec2 off = vec2(h - 0.5, fract(h * 7.7) - 0.5) * 0.4;
	float shown = step(0.4, hash12(id * 1.7 + layer));
	return smoothstep(0.34, 0.18, length(f - off)) * shown;
}

void vertex() {
	v_height = VERTEX.y;
}

void fragment() {
	float window = step(5.0, UV2.x);
	float share = fract(UV2.x);
	float strength = UV2.y * COLOR.a * gain;
	float u = UV.x;
	float pulse = hose_pulse(u, share, clock);
	// The cracks between staves.
	float f = fract(UV.y * 8.0);
	float seam = smoothstep(0.8, 1.0, f) + smoothstep(0.2, 0.0, f);
	vec3 emit = glow_color * strength * (seam * (1.0 + 7.0 * pulse) + 0.12 + 2.4 * pulse);
	// A hot pale core in the pulse, so it reads over the green stripes as a bright band.
	emit += vec3(0.95, 1.0, 0.8) * strength * 2.2 * pulse * pulse;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	float lit = clamp(strength * pulse, 0.0, 1.0);
	if (window > 0.5) {
		float b = 0.0;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			b += bubbles(vec2(u * 3.2 - clock * (0.7 + fi * 0.4), UV.y * 4.0), fi);
		}
		ROUGHNESS = 0.2;
		float own = 0.55 + 0.45 * gain;
		emit = glow_color * own * (1.6 + 0.7 * pulse * gain + b * 3.0);
		ALBEDO = mix(COLOR.rgb, glow_color * 0.5, 0.5);
		lit = 1.0;
	}
	EMISSION = emit;
	float under = smoothstep(-0.2, -0.08, v_height);
	ALPHA = clamp(0.9 + 0.1 * lit, 0.0, 1.0) * under;
}
