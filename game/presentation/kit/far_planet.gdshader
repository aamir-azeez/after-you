shader_type spatial;
render_mode unshaded, fog_disabled;
// A far giant (kit/far_sky.gd): soft painted bands that drift slowly round it, one round storm, a lit side and a side that
// sinks into the sky, with a thin bright rim of air.
uniform vec3 light : source_color = vec3(1.0, 0.9, 0.8);
uniform vec3 dark : source_color = vec3(0.9, 0.7, 0.6);
uniform vec3 spot : source_color = vec3(1.0, 0.8, 0.7);
uniform vec3 haze : source_color = vec3(0.21, 0.19, 0.42);
uniform vec3 key : source_color = vec3(1.0, 0.95, 0.85);
uniform float bands = 5.0;
uniform float keep = 0.85;
uniform float clock = 0.0;
varying vec3 at;
void vertex() { at = normalize(VERTEX); }
void fragment() {
	float turn = atan(at.x, at.z) + clock * 0.012;
	float wave = at.y * bands + 0.10 * sin(turn * 3.0 + at.y * 4.0) + 0.05 * sin(turn * 7.0 - at.y * 9.0);
	float band = smoothstep(0.30, 0.42, abs(fract(wave) - 0.5) * 1.0);
	float fine = 0.5 + 0.5 * sin(wave * 18.0);
	vec3 body = mix(light, dark, band * 0.85 + fine * 0.10);
	vec2 storm = vec2(sin(turn * 0.5 + 0.2) * 2.0, (at.y + 0.26) * 3.4);
	float eye = length(storm);
	body = mix(body, mix(spot, light, 0.5 + 0.5 * sin(eye * 17.0)), 1.0 - smoothstep(0.40, 0.46, eye));
	vec3 n = normalize(NORMAL);
	float lit = smoothstep(-0.30, 0.80, dot(n, vec3(-0.52, 0.62, 0.59)));
	float rim = pow(1.0 - clamp(n.z, 0.0, 1.0), 2.6);
	vec3 col = mix(haze, body * mix(vec3(1.0), key, 0.6), keep * (0.22 + 0.78 * lit));
	ALBEDO = mix(col, mix(key, light, 0.4), rim * lit * 0.6);
}
