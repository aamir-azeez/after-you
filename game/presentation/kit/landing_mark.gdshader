shader_type spatial;
// World kit landing mark (landing_mark.gd): a disc lying on what is under a jumping pip. A dark edge, a
// bright line inside it read on any ground, light or dark, and at a phone's size. The fill in the pip's colour lets the ground through.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 line : source_color = vec3(1.0);
uniform vec3 edge : source_color = vec3(0.16, 0.12, 0.2);
uniform float fill = 0.75;
// Its radius (m), its dark edge's width.
uniform vec2 form = vec2(0.34, 0.055);
uniform float strength = 1.0;
// How far toward the camera it is drawn (m), so a bumpy top doesn't hide it.
uniform float lift = 0.02;

varying vec2 local;

void vertex() {
	local = VERTEX.xz * (form.x + 0.12);
	vec4 seen = MODELVIEW_MATRIX * vec4(local.x, 0.0, local.y, 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * (seen + vec4(0.0, 0.0, lift, 0.0));
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	float off = length(local) - form.x;
	float soft = fwidth(off) * 0.75 + 0.001;
	// Out to the edge's outside, in from its inside, and the line just within.
	float whole = 1.0 - smoothstep(-soft, soft, off);
	float inside = 1.0 - smoothstep(-soft, soft, off + form.y);
	float bright = inside * smoothstep(-soft, soft, off + form.y * 1.7);
	ALBEDO = mix(mix(edge, tint, inside), line, bright);
	ALPHA = strength * whole * mix(mix(0.8, fill, inside), 1.0, bright);
}
