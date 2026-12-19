shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// The raised band while the ball rolls: it fades by how much of the exposure
// it still covers, so it thins into the smear instead of vanishing.
// One material per band (plain uniforms), made once; values are in world space.
#include "res://presentation/ball_spin_coverage.gdshaderinc"
uniform vec4 band_color : source_color = vec4(0.20, 0.29, 0.36, 1.0);
uniform vec3 ball_center = vec3(0.0);
uniform vec3 band_normal = vec3(1.0, 0.0, 0.0);
uniform vec3 spin_axis = vec3(0.0, 0.0, 1.0);
uniform float exposure_angle = 0.0;
uniform float band_half_width = 0.30;
uniform int taps = 12;
uniform float tail_weight = 0.35;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	ALBEDO = band_color.rgb;
	ROUGHNESS = 0.9;
	ALPHA = spin_coverage(world_position - ball_center, safe_direction(band_normal, vec3(1.0, 0.0, 0.0)), safe_direction(spin_axis, vec3(0.0, 0.0, 1.0)), clamp_finite(exposure_angle, 0.0, 12.6), clamp_finite(band_half_width, 0.0, 1.0), clamp(taps, 1, 32), clamp_finite(tail_weight, 0.0, 1.0));
}
