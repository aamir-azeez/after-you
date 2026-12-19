shader_type spatial;
// A pip's trail marks (kit/trail_kit.gd): one MultiMesh per pip, a mark per
// instance, all drawn with this one shared material. Each mark lies flat on
// the floor where the pip passed (in a picture of a pip it stands up beside
// it), turns and drifts a little, fades out by the end of its life as a footprint does. Placed by the
// instance's transform; the instance's custom data holds its birth (seconds
// of the pip's own trail clock), its first turn, its drift's heading and
// which of the two colours it takes. The clock is a parameter of the pip's own material copy, written
// from the pip's own clock while a mark lives, never the engine's time.
// Unlit and see-through at most `opacity`, writing no depth, so pads, floor
// letters and pair tags drawn after it stay on top.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// All plain parameters of the pip's own material copy, never instance uniforms
// (GL Compatibility on phones can read garbage from those); a bad value is held
// finite and in range below.
// How strong a fresh mark is: at most 0.6 on the floor (kit/trail_kit.gd
// OPACITY); a pictured pip's still sample is drawn stronger.
uniform float trail_opacity = 0.38;
uniform float trail_clock = 0.0;
// Seconds a mark lives, metres a second it drifts, radians a second it turns.
uniform float trail_life = 6.0;
uniform float trail_drift = 0.04;
uniform float trail_spin = 0.35;
// The two colours (the palette's values), and the race ghost's strength.
uniform vec3 trail_color_a = vec3(1.0);
uniform vec3 trail_color_b = vec3(1.0);
uniform float veil = 1.0;

varying float fade;
varying vec3 tint;

void vertex() {
	float life = trail_life > 0.01 ? min(trail_life, 600.0) : 0.01;
	float clock = abs(trail_clock) < 1000000.0 ? trail_clock : -1000000.0;
	float spin = abs(trail_spin) < 100.0 ? trail_spin : 0.0;
	float drifting = abs(trail_drift) < 100.0 ? trail_drift : 0.0;
	float age = clock - INSTANCE_CUSTOM.x;
	float alive = age >= 0.0 && age <= life ? 1.0 : 0.0;
	age = max(age, 0.0);
	// Fading to nothing over its life the way a footprint does
	// (kit/footprint.gdshader): full when dropped, then squared down.
	float left = clamp(1.0 - age / life, 0.0, 1.0);
	fade = alive * left * left;
	// Half the marks turn one way, half the other (from the drift's heading).
	float turn_way = sin(INSTANCE_CUSTOM.z * 7.0) < 0.0 ? -1.0 : 1.0;
	float a = INSTANCE_CUSTOM.y + turn_way * spin * age;
	vec2 turned = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xz;
	vec2 drift = vec2(cos(INSTANCE_CUSTOM.z), sin(INSTANCE_CUSTOM.z)) * drifting * age;
	VERTEX = vec3(turned.x + drift.x, VERTEX.y, turned.y + drift.y) * alive;
	// The shape's own shade (its darker outer band, kit/flat_shapes.gd, in UV.x) on the colour.
	tint = (INSTANCE_CUSTOM.w < 0.5 ? trail_color_a : trail_color_b) * UV.x;
}

void fragment() {
	ALBEDO = tint;
	ALPHA = fade * (trail_opacity > 0.0 ? min(trail_opacity, 1.0) : 0.0) * (veil > 0.0 ? min(veil, 1.0) : 0.0);
}
