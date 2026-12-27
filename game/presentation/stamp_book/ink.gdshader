shader_type canvas_item;
// Stamp ink that never sits quite evenly: wobbled edges, faint patches and a fine grain. Still: nothing here moves.

uniform float seed = 0.0;

float hash(vec2 at) {
	vec3 mixed = fract(vec3(at.xyx) * 0.1031);
	mixed += dot(mixed, mixed.yzx + 33.33);
	return fract((mixed.x + mixed.y) * mixed.z);
}

float noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = fract(at);
	part = part * part * (3.0 - 2.0 * part);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), part.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), part.x), part.y);
}

void fragment() {
	// In the print's own units (presentation/letter/stamp_art.gd PRINT).
	vec2 at = UV * 112.0 + vec2(seed * 31.0, seed * 17.0);
	vec2 wobble = vec2(noise(at * 0.09), noise(at * 0.09 + vec2(41.0, 7.0))) - 0.5;
	vec4 ink = texture(TEXTURE, UV + wobble * 1.7 / 112.0);
	float patches = noise(at * 0.055) * 0.7 + noise(at * 0.14) * 0.3;
	ink.a *= smoothstep(0.14, 0.44, patches) * 0.3 + 0.7;
	ink.a *= 1.0 - smoothstep(0.7, 0.95, noise(at * 0.7)) * 0.4;
	COLOR = ink;
}
