shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// The planet's ring: bands of dust, fading at both edges.
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float body = smoothstep(0.60, 0.64, r) * (1.0 - smoothstep(0.94, 0.99, r));
	float gap = 1.0 - 0.8 * smoothstep(0.775, 0.785, r) * (1.0 - smoothstep(0.805, 0.815, r));
	float grain = 0.72 + 0.28 * sin(r * 90.0) * sin(r * 37.0 + 1.0);
	ALBEDO = mix(vec3(0.93, 0.80, 0.68), vec3(0.76, 0.62, 0.78), smoothstep(0.62, 0.95, r)) * tint;
	ALPHA = body * gap * grain * 0.72;
}
