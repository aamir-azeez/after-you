shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
// One material per capsule, made once (a plain uniform, never an instance
// uniform: GL Compatibility on phones can read garbage from those).
uniform vec4 trail_color : source_color = vec4(0.91, 0.93, 0.84, 0.12);
void fragment() {
	// A bad value (NaN, Inf) draws nothing instead of a block.
	vec4 tint = trail_color;
	if (any(isnan(tint)) || any(isinf(tint))) discard;
	ALBEDO = clamp(tint.rgb, 0.0, 1.0);
	// Feather the rounded silhouette instead of duplicating a pickable ball.
	ALPHA = clamp(tint.a, 0.0, 1.0) * pow(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 1.6) * pow(1.0 - UV.y, 0.6);
}
