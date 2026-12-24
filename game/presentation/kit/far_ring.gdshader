shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// A giant's ring (kit/far_sky.gd): painted bands of dust, soft at both edges, dimmed where the giant's shadow falls.
uniform vec3 light : source_color = vec3(1.0, 0.9, 0.75);
uniform vec3 dark : source_color = vec3(0.8, 0.6, 0.75);
uniform float keep = 0.85;
uniform float clock = 0.0;
void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float r = length(q);
	float body = smoothstep(0.60, 0.63, r) * (1.0 - smoothstep(0.95, 0.99, r));
	float gap = 1.0 - 0.85 * smoothstep(0.770, 0.782, r) * (1.0 - smoothstep(0.806, 0.818, r));
	float grain = 0.80 + 0.20 * sin(r * 78.0) * sin(r * 33.0 + 1.0);
	float glint = 0.06 * sin(atan(q.y, q.x) * 9.0 + clock * 0.1 + r * 30.0);
	ALBEDO = mix(light, dark, smoothstep(0.62, 0.95, r) * 0.9) + glint;
	ALPHA = body * gap * grain * keep;
}
