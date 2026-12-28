shader_type canvas_item;
// The dark over a talk (talk_air.gd), let through round what is lit: a soft round hole each.

const int MOST = 6;
// [where (this rect's own pixels), how wide (pixels), how clear in the middle (0 to 1)].
uniform vec4 holes[MOST];
uniform int count = 0;
varying vec2 here;

void vertex() {
	here = VERTEX;
}

void fragment() {
	for (int i = 0; i < count; i++) {
		float off = distance(here, holes[i].xy) / max(holes[i].z, 1.0);
		COLOR.a *= 1.0 - holes[i].w * (1.0 - smoothstep(0.35, 1.0, off));
	}
}
