shader_type spatial;
render_mode unshaded, fog_disabled;
// A far planet: soft bands, a lit side and a hazy dark one that sinks into the sky.
uniform vec3 light : source_color;
uniform vec3 dark : source_color;
uniform float bands = 5.0;
uniform vec3 haze : source_color = vec3(0.21, 0.19, 0.42);
varying vec3 spot;
void vertex() { spot = normalize(VERTEX); }
void fragment() {
	float wave = sin(spot.y * bands * 3.1 + sin(spot.x * 3.0 + spot.z * 2.0) * 0.35) * 0.5 + 0.5;
	float fine = sin(spot.y * bands * 7.3 + spot.x * 1.5) * 0.5 + 0.5;
	vec3 body = bands > 0.0 ? mix(light, mix(light, dark, 0.75), smoothstep(0.35, 0.75, wave) * 0.8 + fine * 0.12) : mix(light, dark, smoothstep(0.55, 0.8, sin(spot.x * 7.0) * sin(spot.y * 8.0 + 1.0) * sin(spot.z * 6.0) + 0.5) * 0.35);
	float lit = smoothstep(-0.35, 0.75, dot(normalize(NORMAL), normalize(vec3(-0.55, 0.62, 0.55))));
	float rim = pow(1.0 - clamp(NORMAL.z, 0.0, 1.0), 2.5);
	vec3 shade = mix(haze, body, 0.16 + 0.70 * lit);
	ALBEDO = mix(shade, mix(haze, light, 0.8), rim * lit * 0.55);
}
