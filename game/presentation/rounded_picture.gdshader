shader_type canvas_item;
// Cuts a small picture's corners round in its own draw. A clipping parent would copy
// the screen for every picture, which a list of them over a playing level cannot afford.
uniform vec2 size = vec2(168.0, 95.0);
uniform float radius = 10.0;

// Local pixels, not UV: a cropped picture draws only part of its texture.
varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 corner = abs(at - size * 0.5) - (size * 0.5 - radius);
	float beyond = length(max(corner, vec2(0.0))) - radius;
	float edge = max(fwidth(beyond), 0.001);
	COLOR.a *= 1.0 - smoothstep(-edge, 0.0, beyond);
}
