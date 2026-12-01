shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Puffs of steam over a hose run's vents (kit/hose_run.gd): camera-facing cards
// rising off each vent and thinning as they go, one mesh for every vent of a run.
// Vertex data: VERTEX is the vent's mouth, UV the card's corner (-1 to 1),
//   COLOR.r where in its rise the puff begins (0 to 1)
//   COLOR.g its size at birth (m)
//   COLOR.b how far it drifts as it rises, packed (b * 0.5 - 0.15 m; HoseRun DRIFT_*)
//   COLOR.a how thick it is, packed (a * 1.2; HoseRun STEAM_MAX): the run's own clue strength
// Nothing here reads TIME: `clock` is the world's, so a held world and Reduce
// motion show a still wisp. The model is never rotated or scaled, so a card's
// camera-facing offset is added in model space.

uniform float clock = 0.0;
uniform float gain = 1.0;
uniform float rise = 1.5;
uniform float rate = 0.22;
uniform vec3 tint : source_color = vec3(0.9, 0.95, 0.9);

varying float v_alpha;

void vertex() {
	float life = fract(clock * rate + COLOR.r);
	float size = COLOR.g * (0.6 + life * 1.7);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	VERTEX += vec3((COLOR.b * 0.5 - 0.15) * life, life * rise, 0.0) + (right * UV.x + up * UV.y) * size;
	v_alpha = COLOR.a * 1.2 * gain * smoothstep(0.0, 0.18, life) * pow(1.0 - life, 1.4) * 0.9;
}

void fragment() {
	float d = length(UV);
	ALBEDO = tint;
	ALPHA = v_alpha * smoothstep(1.0, 0.25, d);
}
