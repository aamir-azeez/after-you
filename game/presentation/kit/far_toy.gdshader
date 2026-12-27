shader_type spatial;
render_mode unshaded, fog_disabled;
// A far moon, rocket or little house (kit/far_sky.gd): one mesh with its colours on its vertices (alpha 0: that part glows),
// lit softly from the upper left and sunk toward the sky's own colour the farther off it is.
uniform vec3 haze : source_color = vec3(0.5, 0.5, 0.7);
uniform vec3 key : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 shade : source_color = vec3(0.5, 0.48, 0.7);
// How much of its own colour is left, 0 to 1.
uniform float keep = 0.7;
varying vec3 tint;
void vertex() {
	tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)), step(0.04045, tint));
}
void fragment() {
	vec3 n = normalize(NORMAL);
	float lit = smoothstep(-0.45, 0.85, dot(n, vec3(-0.52, 0.62, 0.59)));
	float rim = pow(1.0 - clamp(n.z, 0.0, 1.0), 3.0) * lit;
	vec3 body = tint * mix(shade, key, lit) + key * tint * rim * 0.35;
	ALBEDO = mix(mix(haze, body, keep), tint * 1.12, (1.0 - COLOR.a) * 0.9);
}
