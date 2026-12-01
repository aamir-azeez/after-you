shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// A hose run's body (kit/hose_run.gd): weathered stave pipe, one mesh a run.
// Vertex data:
//   COLOR.rgb  the wood, moss and rope, already worked out per vertex (linear)
//   COLOR.a    1 on the pipe (it may glow), 0 on its stakes
//   UV.x       metres along the pipe, running toward where it leads
//   UV.y       the way round, 0 to 1 (eight staves)
//   UV2.x      1 in a glass window (a sight glass with bubbles in it)
//   UV2.y      how strongly the pipe glows (0 to 1.2): the run's own clue strength
// Something seeps through the cracks between the staves and a slow pulse runs
// the pipe's length; the sight glasses show little bubbles drifting along.
// Nothing here reads TIME: `clock` is the world's (fog_marsh_world.gd), so a
// held world and Reduce motion show the same still pipe. No screen, depth or
// texture reads.

uniform float clock = 0.0;
// How much of the run's own strength shows: the level raises it stage by stage (fog_marsh_world.gd).
uniform float gain = 1.0;
uniform vec3 glow_color : source_color = vec3(0.62, 0.86, 0.48);

float hash12(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

// One layer of drifting bubbles: a disk in some of the cells, moving with the flow.
float bubbles(vec2 p, float layer) {
	vec2 q = p * vec2(1.0 + 0.37 * layer, 1.0) + vec2(layer * 7.3, layer * 3.1);
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = hash12(id + layer);
	vec2 off = vec2(h - 0.5, fract(h * 7.7) - 0.5) * 0.45;
	float shown = step(0.5, hash12(id * 1.7 + layer));
	return smoothstep(0.24, 0.1, length(f - off)) * shown;
}

void fragment() {
	float window = UV2.x;
	float strength = UV2.y * COLOR.a * gain;
	float u = UV.x;
	// A slow pulse travelling along the run, a bright band every few metres.
	float pulse = pow(0.5 + 0.5 * sin(u * 0.9 - clock * 1.25), 4.0);
	// The cracks between staves.
	float f = fract(UV.y * 8.0);
	float seam = smoothstep(0.8, 1.0, f) + smoothstep(0.2, 0.0, f);
	vec3 emit = glow_color * strength * (seam * (0.9 + 2.4 * pulse) + 0.1 + 0.35 * pulse);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
	if (window > 0.5) {
		float b = 0.0;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			b += bubbles(vec2(u * 6.0 - clock * (1.0 + fi * 0.45), UV.y * 7.0), fi);
		}
		ROUGHNESS = 0.2;
		emit = glow_color * strength * (0.8 + 1.0 * pulse + b * 3.5);
	}
	EMISSION = emit;
}
