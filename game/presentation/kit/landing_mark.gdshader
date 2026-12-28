shader_type spatial;
// World kit landing mark (landing_mark.gd): a ring, or a rounded square, lying on what a jumping pip comes down on. A bright line
// in the pip's colour between two dark ones reads on any ground, light or dark, and a faint glow fills it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 edge : source_color = vec3(0.16, 0.12, 0.2);
// Half its size (m), how round its corners are (0 to 1 of the shorter half), half its line's width.
uniform vec4 form = vec4(0.34, 0.34, 1.0, 0.03);
uniform float strength = 1.0;
// How far toward the camera it is drawn (m), so a bumpy top doesn't hide it.
uniform float lift = 0.02;

varying vec2 local;

void vertex() {
	local = VERTEX.xz * (form.xy + 0.12);
	vec4 seen = MODELVIEW_MATRIX * vec4(local.x, 0.0, local.y, 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * (seen + vec4(0.0, 0.0, lift, 0.0));
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	float corner = form.z * min(form.x, form.y);
	vec2 inside = max(form.xy - corner, vec2(0.0));
	vec2 past = abs(local) - inside;
	float off = length(max(past, vec2(0.0))) + min(max(past.x, past.y), 0.0) - corner;
	float line = 1.0 - smoothstep(form.w * 0.75, form.w * 1.15, abs(off));
	float dark = (1.0 - smoothstep(form.w * 1.3, form.w * 2.2, abs(off))) * 0.55;
	float glow = off < 0.0 ? 0.22 * smoothstep(-min(form.x, form.y), 0.0, off) + 0.06 : 0.0;
	ALBEDO = mix(dark > glow ? edge : tint, tint, line);
	ALPHA = strength * max(line, max(dark, glow));
}
