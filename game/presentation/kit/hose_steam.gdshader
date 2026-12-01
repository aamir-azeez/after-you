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
// motion show a still set of puffs. The model is never rotated or scaled, so a card's
// camera-facing offset is added in model space.

uniform float clock = 0.0;
uniform float gain = 1.0;
uniform float rise = 1.5;
uniform float rate = 0.22;
uniform vec3 tint : source_color = vec3(0.78, 0.84, 0.8);
// The glow tints a puff a little, most where it leaves the vent.
uniform vec3 glow_tint : source_color = vec3(0.62, 0.86, 0.48);

varying float v_alpha;
varying float v_seed;
varying float v_life;

void vertex() {
	float life = fract(clock * rate + COLOR.r);
	float size = COLOR.g * (0.5 + life * 0.9);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	VERTEX += vec3((COLOR.b * 0.5 - 0.15) * life, life * rise, 0.0) + (right * UV.x + up * UV.y) * size;
	v_seed = COLOR.r;
	v_life = life;
	v_alpha = COLOR.a * 1.2 * gain * smoothstep(0.0, 0.12, life) * pow(1.0 - life, 0.8) * 1.3;
}

void fragment() {
	// A soft round blob with a lumpy rim (each puff its own lumps), brightest in the middle.
	float lump = 1.0 + 0.1 * sin(atan(UV.y, UV.x) * 5.0 + v_seed * 40.0);
	float d = length(UV) * lump;
	float body = smoothstep(1.0, 0.55, d);
	// Lit from above: the underside a shade darker, so a puff keeps its shape against the pale fog.
	ALBEDO = mix(tint, glow_tint, 0.3 * (1.0 - v_life) + 0.08) * (0.82 + 0.18 * clamp(UV.y * 0.5 + 0.5, 0.0, 1.0)) + vec3(0.1) * body * body;
	ALPHA = clamp(v_alpha * body * (0.7 + 0.3 * body), 0.0, 1.0);
}
