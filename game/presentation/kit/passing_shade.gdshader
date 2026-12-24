shader_type spatial;
// The shadow of something big and round high over a space level (kit/passing_shade.gd): one flat overlay just over the floors
// that multiplies what is under it. A bite out of its edge shows in it too, and it stops short of a floor's rounded edge.
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec2 middle;
uniform float radius = 5.0;
uniform float dark = 0.0;
uniform float bite = 0.0;
uniform vec3 tint = vec3(0.52, 0.47, 0.66);
// How soft its edge is, and how far in from a floor's edge it starts (m).
const float SOFT = 0.3;
const float EDGE = 0.16;

varying vec2 spot;
varying vec2 inside;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	inside = UV2 * UV;
}

void fragment() {
	vec2 from = spot - middle;
	float turn = atan(from.y, from.x);
	float reach = radius * (1.0 + 0.012 * sin(turn * 5.0) + 0.008 * sin(turn * 9.0 + 1.0));
	float shade = 1.0 - smoothstep(reach - SOFT, reach + SOFT, length(from));
	float bitten = distance(from, vec2(0.62, 0.6) * radius);
	shade *= mix(1.0, smoothstep(radius * 0.36 - SOFT, radius * 0.36 + SOFT, bitten), bite);
	vec2 left = UV2 - abs(inside);
	shade *= smoothstep(0.0, EDGE, min(left.x, left.y));
	ALBEDO = mix(vec3(1.0), tint, shade * dark);
}
