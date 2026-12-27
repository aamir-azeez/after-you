shader_type spatial;
// One footprint (kit/footprint_trail.gd): a flat quad, an oval print that
// fades out over `life` seconds from the birth time its MultiMesh instance
// holds in INSTANCE_CUSTOM.x, in the paint .yzw holds (black: the plain print). Unlit and writing no depth, so whatever stands
// on it draws over it; a slot never used holds a birth far in the past and
// draws nothing.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint = vec3(0.36, 0.30, 0.22);
uniform float strength = 0.34;
uniform float life = 6.0;
// The trail's clock (seconds), set a few times a second.
uniform float now = 0.0;

varying float age;
varying vec3 paint;

void vertex() {
	age = (now - INSTANCE_CUSTOM.x) / life;
	// A print outside its life has no area, so no fragment reads its age: an
	// age that is not finite (a birth GL Compatibility's half precision could
	// not hold) fails both tests too. Interpolated, such an age is NaN on
	// phone GPUs, which pass NaN through the discard below and draw black.
	float shown = age > -1.0 && age < 1.0 ? 1.0 : 0.0;
	VERTEX *= shown;
	paint = INSTANCE_CUSTOM.yzw;
}

void fragment() {
	// A narrow heel and a broader sole along the quad's length (z).
	vec2 p = UV * 2.0 - 1.0;
	float heel = length(vec2(p.x / 0.45, (p.y - 0.45) / 0.45));
	float sole = length(vec2(p.x / 0.78, (p.y + 0.30) / 0.68));
	float shape = max(smoothstep(1.0, 0.7, heel), smoothstep(1.0, 0.7, sole));
	float fade = clamp(1.0 - age, 0.0, 1.0);
	float painted = step(0.01, max(paint.r, max(paint.g, paint.b)));
	ALBEDO = mix(tint, paint, painted);
	ALPHA = shape * mix(strength, 0.9, painted) * fade * fade;
	if (!(age < 1.0) || !(ALPHA > 0.004)) discard;
}
