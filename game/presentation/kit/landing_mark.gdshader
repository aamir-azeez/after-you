shader_type spatial;
// World kit landing mark (landing_mark.gd): a disc, or a rounded square, lying on what a jumping pip comes down on. A dark edge, a
// bright line inside it and a fill in the pip's colour read on any ground, light or dark, and at a phone's size.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 line : source_color = vec3(1.0);
uniform vec3 edge : source_color = vec3(0.16, 0.12, 0.2);
uniform float fill = 0.92;
// Half its size (m), how round its corners are (0 to 1 of the shorter half), its dark edge's width.
uniform vec4 form = vec4(0.34, 0.34, 1.0, 0.055);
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
	vec2 past = abs(local) - max(form.xy - corner, vec2(0.0));
	float off = length(max(past, vec2(0.0))) + min(max(past.x, past.y), 0.0) - corner;
	float soft = fwidth(off) * 0.75 + 0.001;
	// Out to the edge's outside, in from its inside, and the line just within.
	float whole = 1.0 - smoothstep(-soft, soft, off);
	float inside = 1.0 - smoothstep(-soft, soft, off + form.w);
	float bright = inside * smoothstep(-soft, soft, off + form.w * 1.7);
	ALBEDO = mix(mix(edge, tint, inside), line, bright);
	ALPHA = strength * whole * mix(mix(0.8, fill, inside), 1.0, bright);
}
