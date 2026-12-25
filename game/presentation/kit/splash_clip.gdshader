// A splash kept inside a walled pool (splash_burst.gd keep_inside).
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform mat4 into_frame;
uniform vec4 box;
uniform sampler2D shape : hint_default_white, repeat_disable;
uniform float alpha = 0.0;
varying vec2 at;
void vertex() { at = (into_frame * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	if (at.x < box.x || at.y < box.y || at.x > box.z || at.y > box.w) discard;
	ALBEDO = vec3(1.0);
	ALPHA = alpha * texture(shape, UV).a;
}
