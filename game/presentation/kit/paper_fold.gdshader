shader_type spatial;
// Paper walls folded like a concertina under a pop-up's deck (kit/pieces/pop_up.gd): the paper keeps its length, so as the
// deck comes down every crease goes further in and the walls end up a flat stack. A vertex holds where it is on the walls:
// x and z from -1 to 1 across the deck, y from 1 at the deck to 0 at the foot; UV.x is how far into its crease it stands
// and UV.y which way its panel leans. One draw for a whole pop-up, and nothing is rebuilt as it moves.
render_mode cull_disabled;
uniform vec2 half_size = vec2(0.5);
// The deck's height over the foot now, and at its tallest (m).
uniform float height = 1.0;
uniform float tall = 1.0;
uniform float folds = 4.0;

void vertex() {
	float panel = tall / folds;
	float rise = height / folds;
	float inset = min(sqrt(max(panel * panel - rise * rise, 0.0)), min(half_size.x, half_size.y) * 0.8);
	vec3 out_way = NORMAL;
	VERTEX = vec3(VERTEX.x * (half_size.x - inset * UV.x), -height * (1.0 - VERTEX.y), VERTEX.z * (half_size.y - inset * UV.x));
	NORMAL = normalize(out_way * max(rise, 0.02) + vec3(0.0, UV.y * inset, 0.0));
	if (!OUTPUT_IS_SRGB) COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
