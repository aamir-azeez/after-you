shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;
// A waterfall's water (kit/props.gd "waterfall"): one mesh per fall, drawn
// over its Blender cliff. Every part is a quad or a strip of this one mesh,
// told apart by its vertex colour:
//   alpha 1, r 1  running water: each tier's strip runs flat over its lip
//      (COLOR.g 0), bends over the round crest (g about 0.3 to 0.5), then falls
//      (g 1). UV.x is across (0 to 1), UV.y metres along the flow; UV2 is the
//      strip's width and length in metres. COLOR.b 1 is a sheet hanging free of
//      rock (a curtain, a tongue of a pour).
//   alpha 1, r 0  foam where the water lands, on a ledge or the pool: a heaped
//      churn along the landing line with rings spreading out from it. UV is the
//      spot in -1 to 1 (across, out); UV2 its half size in metres.
//   alpha 0.6  splash: a droplet thrown up off the landing and falling back.
//      The quad's centre is where it starts (VERTEX), UV the corner (-1 to 1),
//      COLOR.g its seed, UV2 its height and reach in metres, COLOR.b its size.
//   alpha 0.3  mist: a soft puff rising and thinning off the landing (same
//      fields as a splash).
// The sheet is thick and bright at the crest and thins as it falls, breaking
// into streaks and a ragged, dissolving foot; its sides are soft and ragged
// too. Nothing here reads TIME: `clock` is the world's (presentation/
// water_world.gd), so a held world and Reduce motion show still water and a
// capture steps it exactly. Splash and mist are made in the vertex stage from
// `clock` (no particle node, no per-frame work). No depth, screen or texture
// reads.

uniform vec4 water_color : source_color = vec4(0.72, 0.87, 0.91, 0.78);
uniform vec4 foam_color : source_color = vec4(0.97, 0.99, 1.0, 1.0);
uniform float clock = 0.0;
// How far a strip's soft sides may reach in (share of its width) and how much
// they wave: a narrow stream (kit/gorge.gd) keeps its width with small values.
uniform float edge_reach = 0.4;
uniform float edge_wave = 1.0;

// The model's own height at each spot of running water: what stretches the
// pattern where the water drops (fragment).
varying float height;

float hash12(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	height = VERTEX.y;
	// Splash and mist: a quad that leaves its landing spot, rises and falls
	// back (a splash) or drifts up and thins (mist), always facing the camera.
	if (COLOR.a < 0.75) {
		float seed = COLOR.g;
		bool mist = COLOR.a < 0.45;
		float rate = mist ? 0.16 + 0.1 * hash12(vec2(seed, 1.7)) : 0.55 + 0.45 * hash12(vec2(seed, 1.7));
		float life = fract(clock * rate + seed * 7.0);
		float arc = 4.0 * life * (1.0 - life);
		float out_dir = hash12(vec2(seed, 5.3)) - 0.5;
		// Splash: up along an arc, out over the pool (toward +z, the fall's face).
		// Mist: up and out slowly, growing.
		float reach = UV2.y;
		vec3 drift = vec3(out_dir * reach * 1.6 * life, UV2.x * (mist ? life : arc), reach * (0.3 + 0.7 * hash12(vec2(seed, 9.1))) * life);
		float size = COLOR.b * (mist ? mix(0.7, 1.6, life) : mix(1.0, 0.45, life));
		vec3 right = normalize(inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[0].xyz);
		vec3 up = normalize(inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[1].xyz);
		VERTEX += drift + (right * UV.x + up * UV.y) * size;
		// Passed on: how far along its life it is, in COLOR.b.
		COLOR.b = life;
	}
}

void fragment() {
	vec3 col;
	float alpha;
	if (COLOR.a < 0.75) {
		float life = COLOR.b;
		float d = length(UV);
		bool mist = COLOR.a < 0.45;
		if (mist) {
			// A soft puff: faded in and out, never a hard disc.
			alpha = (1.0 - smoothstep(0.1, 1.0, d)) * sin(life * 3.14159) * 0.3;
			col = foam_color.rgb;
		} else {
			// A droplet: a bright, soft disc that thins as it falls back.
			alpha = (1.0 - smoothstep(0.45, 1.0, d)) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.55, 1.0, life)) * 0.9;
			col = foam_color.rgb;
		}
	} else if (COLOR.r > 0.5) {
		float falling = COLOR.g;
		// COLOR.b 1: a sheet hanging free of rock: thick water, more white, soft
		// ragged sides.
		float sheet = COLOR.b;
		float width = UV2.x;
		float length_m = UV2.y;
		float across = UV.x * width;
		float to_end = length_m - UV.y;
		// Faster and longer streaks once the water drops: half of each metre
		// fallen is taken back off the way run, so the pattern is twice as long
		// and twice as fast on a drop and unchanged on the flat. Only the clock
		// may scroll it, at one speed: a speed or a scale that changes along the
		// strip would squeeze the pattern tighter every second the clock runs,
		// into square flecks.
		float along = UV.y + height * 0.5 - clock * 1.1;
		// A widening stream (the springs' beds): its streaks fan out from the
		// narrow end, each on its own line of UV.x, instead of running parallel.
		// COLOR.r carries the widest row's width (m, 0.55 to 0.95 for 0 to 8; 1: no fan).
		float fan_wide = COLOR.r < 0.97 ? (COLOR.r - 0.55) * 20.0 : width;
		float across_fan = UV.x * fan_wide;
		// Where the fan is narrow its lines crowd together: the detail fades out
		// there (no pixel-fine zigzag) and the streaks come in as it widens.
		float detail = smoothstep(0.4, 0.9, width / max(fan_wide, width));
		float run = smoothstep(0.0, 0.25, falling);
		float a = noise(vec2(across_fan * 7.0, along * 0.9));
		float b = noise(vec2(across_fan * 19.0 + 3.1, along * 1.2));
		// The ripples are long and soft, never round flecks.
		// Seen from far (a wide or zoomed-out camera, a small screen) a noise cell
		// shrinks under a few pixels and its flecks crawl as white speckle. Each
		// octave fades to its average once its cells are under about 3 pixels, so
		// the face stays smooth water from any camera and graphics level.
		vec2 foot_a = fwidth(vec2(across_fan * 7.0, along * 0.9));
		vec2 foot_b = fwidth(vec2(across_fan * 19.0, along * 1.2));
		a = mix(a, 0.5, smoothstep(0.2, 0.45, max(foot_a.x, foot_a.y)));
		b = mix(b, 0.5, smoothstep(0.2, 0.45, max(foot_b.x, foot_b.y)));
		// Streaks that pull apart the nearer the foot: more gaps.
		float apart = falling * (1.0 - smoothstep(0.0, 2.2, to_end));
		float streak = smoothstep(mix(0.52, 0.4, sheet) + apart * 0.1, mix(1.0, 0.86, run), mix(0.5, a * 0.62 + b * 0.38, detail));
		// The round crest: where the water bends over the lip it is thick, bright
		// and a little clearer in its body, then it settles into the fall.
		float crest = smoothstep(0.05, 0.3, falling) * (1.0 - smoothstep(0.5, 0.95, falling));
		// White and broken as it nears the foot.
		float white = smoothstep(length_m - 1.1, length_m - 0.1, UV.y) * falling;
		// Soft ragged sides, wider on a free sheet; the fringe wobbles as it flows.
		float edge = min(across, width - across);
		float side = step(0.5, UV.x) * 7.0;
		float wobble = noise(vec2(UV.y * 2.3 - clock * 1.2, side));
		float ragged = min(mix(0.12 + 0.12 * wobble, 0.1 + 0.34 * wobble, sheet), width * edge_reach);
		float soft = smoothstep(0.0, ragged, edge + (wobble - 0.5) * 0.08 * edge_wave);
		// A free sheet's edge catches the light in a thin fringe, not a hard line.
		float fringe = sheet * (1.0 - smoothstep(0.0, ragged * 0.6, edge)) * 0.35;
		// Fine glints running down with the water.
		// Soft, long glints running down with the water (not square dots).
		vec2 gcell = vec2(across * 22.0, along * 4.0);
		vec2 gin = sin(fract(gcell) * 3.14159);
		float glint = step(0.99, hash12(floor(gcell))) * gin.x * gin.y * falling * (1.0 - smoothstep(0.25, 0.5, max(fwidth(gcell.x), fwidth(gcell.y))));
		float bright = clamp(streak * 0.85 + white * 0.55 + glint + crest * 0.45 + fringe, 0.0, 1.0);
		col = mix(water_color.rgb * mix(0.92, 1.0, falling), foam_color.rgb, bright);
		// Thick at the crest, thinner and holed toward the foot.
		float thick = mix(mix(water_color.a, 0.74, sheet), 1.0, max(bright * 0.9, crest * 0.8));
		float thin = mix(1.0, 0.62, falling * smoothstep(0.0, length_m, UV.y) * (1.0 - crest));
		// The foot breaks up: noise eats the water away over its last metre or so
		// instead of ending in a line, and the foam and spray take over.
		float noise_foot = noise(vec2(across * 5.0 + 11.0, along * 2.0));
		float dissolve = mix(1.0, smoothstep(0.0, 1.0, (to_end + (noise_foot - 0.5) * 0.9) / 1.1), falling * mix(0.75, 1.0, sheet));
		// Faded in where it starts, so the stream above the top lip comes from
		// the banks rather than ending square.
		alpha = thick * thin * soft * dissolve * smoothstep(0.0, 0.8, UV.y);
	} else {
		vec2 half_m = UV2;
		vec2 p = UV * half_m;
		// Distance (m) from the landing line: the long axis of the quad, then
		// out from it to either side (a stadium, so a wide fall's ends round off).
		float h_long = max(half_m.x, half_m.y);
		float h_short = max(min(half_m.x, half_m.y), 0.001);
		vec2 q = abs(p);
		float along_line = half_m.x >= half_m.y ? q.x : q.y;
		float off_line = half_m.x >= half_m.y ? q.y : q.x;
		float over = max(along_line - (h_long - h_short), 0.0);
		float churn = noise(p * 3.2 + vec2(clock * 0.9, -clock * 0.6)) * 0.6 + noise(p * 7.5 - vec2(clock * 0.5, clock * 1.1)) * 0.4;
		float churn_far = noise(p * 1.7 - vec2(clock * 0.35, clock * 0.5));
		float dist = length(vec2(over, off_line)) + (churn - 0.5) * 0.22 * min(h_short * 2.0, 1.0);
		float dn = dist / h_short;
		float scale = min(h_short, 0.9);
		// Heaped white where the water lands, frayed at its rim.
		float heap = 1.0 - smoothstep(0.1 * scale, 0.46 * scale + 0.06, dist);
		// Rings spreading out over the pool: three or four, thick and bright near
		// the landing, thinning and fading with distance, broken by the churn.
		float wave = 0.34 * mix(0.6, 1.0, scale);
		float ph = fract(dist / wave - clock * 0.4);
		float ring = (1.0 - smoothstep(0.0, mix(0.16, 0.08, dn), abs(ph - 0.5))) * smoothstep(0.28 * scale, 0.55 * scale + 0.04, dist) * smoothstep(0.28, 0.62, churn_far * 0.5 + churn * 0.5) * (1.0 - smoothstep(0.35, 0.95, dn));
		// Flecks and bubbles over the churn.
		float flecks = smoothstep(0.62, 0.8, churn) * (1.0 - smoothstep(0.3, 0.8, dn));
		float foam = clamp(max(heap * mix(0.8, 1.0, churn), max(ring * 0.75, flecks * 0.65)), 0.0, 1.0);
		col = foam_color.rgb * mix(0.94, 1.0, churn);
		alpha = foam * (1.0 - smoothstep(0.75, 1.0, dn));
	}
	ALBEDO = col;
	ALPHA = alpha;
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
	// A little of its own light, so the water reads bright in the cliff's shade.
	EMISSION = col * 0.18;
}
