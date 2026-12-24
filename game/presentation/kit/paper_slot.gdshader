shader_type spatial;
// A picture cut out of paper that slides up through a slot in the page with a pop-up's deck (kit/pieces/pop_up.gd): whatever
// is still under the page is not drawn.
render_mode cull_back;
// How far the page lies under the deck now (m).
uniform float height = 1.0;
varying float up;

void vertex() {
	up = VERTEX.y;
	if (!OUTPUT_IS_SRGB) COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	if (up < -height) discard;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
}
