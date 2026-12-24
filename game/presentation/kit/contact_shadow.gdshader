shader_type spatial;
// A soft contact shadow under something that moves (kit/contact_shadows.gd):
// a flat quad, darkest over the thing's footprint and fading out past its
// edge. What stands still is baked into its floor instead
// (ground_shade.gdshader), in the same warm dark. A world draws all of its
// moving shadows in one MultiMesh with this look; a pip draws its own with the
// same look (spirit_visual.gd). Unlit, it multiplies the floor under it,
// writing no depth, so whatever stands on it draws over it.
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// What full shade multiplies the floor by (ground_shade.gdshader's dark_tint).
uniform vec3 tint = vec3(0.50, 0.47, 0.40);
// A MultiMesh instance gives its shape in INSTANCE_CUSTOM: the footprint's half
// width and depth (metres), how far the shadow fades out past it, and how round
// it is (0 a box, 1 an ellipse); its colour's alpha scales its strength.
// A single quad (a pip's) gives the shape here instead and is sized in metres.
uniform bool from_instance = true;
uniform vec4 shape = vec4(0.1, 0.1, 0.2, 1.0);
// The world's strength (the graphics quality softens it). A plain material
// uniform, never one set per instance: GL Compatibility reads those
// from one shared texture by a per-draw offset, and on phones a pip
// rebuilt in a later turn read garbage there, drawing black or pink blocks
// over exactly this shadow's disc inside the pip's ring.
uniform float shadow_strength = 0.55;

// A single quad's soft sun shadow too (a pip's): where it falls from the
// quad's middle (world x, z per unit of the quad's size), its radius and how
// far it fades past it; nothing for a zero strength. The darker of the two,
// never their sum.
uniform vec4 sun_cast = vec4(0.0, 0.0, 0.1, 0.1);
uniform float sun_strength = 0.0;

varying vec2 local;
varying vec2 sunward;
varying vec4 form;
varying float weight;

void vertex() {
	form = from_instance ? INSTANCE_CUSTOM : shape;
	// An instance's quad spans -1..1 scaled by its basis to the shadow's outer
	// size; a pip's mesh is already that size in metres.
	local = from_instance ? VERTEX.xz * (form.xy + form.z) : VERTEX.xz;
	weight = from_instance ? COLOR.a : 1.0;
	// Measured in the world, so a turned pip's shadow still falls away from the sun.
	sunward = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xz / max(length(MODEL_MATRIX[0].xyz), 0.001);
}

void fragment() {
	// Distance (metres) outside the footprint, a rounded box whose corners are
	// as round as its `round` share of its shorter half.
	float corner = form.w * min(form.x, form.y);
	vec2 inside = max(form.xy - corner, vec2(0.0));
	float outside = length(max(abs(local) - inside, vec2(0.0))) - corner;
	float fade = clamp(1.0 - outside / max(form.z, 0.001), 0.0, 1.0);
	// Clamped, and NaN fails the test: a bad value can only lose the shade.
	float dark = clamp(shadow_strength * weight, 0.0, 1.0) * fade * fade * (3.0 - 2.0 * fade);
	if (!(dark > 0.0)) dark = 0.0;
	if (!from_instance && sun_strength > 0.0) {
		float along = clamp(dot(sunward, sun_cast.xy) / max(dot(sun_cast.xy, sun_cast.xy), 0.0001), 0.0, 1.0);
		float sun = clamp(1.0 - (length(sunward - sun_cast.xy * along) - sun_cast.z) / max(sun_cast.w, 0.001), 0.0, 1.0);
		dark = max(dark, clamp(sun_strength, 0.0, 1.0) * sun * sun * (3.0 - 2.0 * sun));
	}
	ALBEDO = mix(vec3(1.0), tint, dark);
}
