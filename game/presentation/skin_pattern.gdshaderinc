// A patterned body skin's flat surface marks (presentation/kit/skin_pattern.gd
// writes every uniform from a skin's recipe): colour fields, bands and stamps
// painted on the pip's own mesh, no added geometry. Shared by the head
// (spirit_face_pattern.gdshader, under the eyes) and the torso
// (spirit_body_pattern.gdshader). Coordinates follow the board's notes: the
// surface seen straight on, u 0 at its left edge to 1 at its right, v 0 at its
// top to 1 at its bottom. On the head v goes on below 0 over the top (to
// about -1.3 at the back of the top: crown_top), so a recipe draws on the
// top, which the chapters' high cameras see most; the top takes over only
// where the surface faces up, round its rounded edge, so nothing is squeezed
// on the front, sides or back. The sides and back show the front's fields and
// bands, so they run round with no seam. Stamps are placed in metres. No time
// input: the drift is written from the pip's own clock.

// The surface: its half width (x), the height of v 0 (y) and its height (z), metres.
uniform vec3 surface_map = vec3(0.345, 0.28, 0.56);
// Colours are the palette's values as they are (kit/skin_pattern.gd).
uniform vec3 pattern_base = vec3(0.8);
// Colour fields, each a polygon in uv: its first point, its point count (0:
// none) and how far its edges wander (uv), so they curve softly.
uniform vec2 field_points[24];
uniform vec4 field_info[4];
uniform vec3 field_color[4];
// Bands round the surface: v from, v to, period (u) and amplitude (v) of
// their edges; kind (0 none, 1 zigzag, 2 wave) and the height (v) of an
// accent strip along the top edge.
uniform vec4 band_rows[4];
uniform vec4 band_style[4];
uniform vec3 band_color[4];
uniform vec3 band_edge_color[4];
// Stamps: centre x, y (y unrolled over the head's top) and half width
// (metres) and turn (radians); shape (0 none, 1 a five point star, 2 a five
// lobed leaf) and side (1 the front and top, -1 the back below the top).
uniform vec4 stamp_at[8];
uniform vec4 stamp_style[8];
uniform vec3 stamp_color[8];
// The seam: a column of V stitches down the back, its half width (metres, 0 none).
uniform float seam_half = 0.0;
// A multiplier: the stitches are the yarn under them, this much darker.
uniform vec3 seam_color = vec3(0.8);
// The eyes' safety ovals (metres): centre x (either side), y, radii x, y.
// Stamps never draw inside them. 0: no eyes on this surface.
uniform vec4 safe_eyes = vec4(0.0);
// The slow drift (u), triangle shaped, 0 at rest and under Reduce motion.
uniform float skin_drift = 0.0;
// The bands' flow: how far (in wave periods) their waves have travelled along
// the bands, 0 at rest and under Reduce motion. Every whole period looks the
// same as none, so a flow that grows without end never jumps.
uniform float band_flow = 0.0;
// The bands' turn (u per radian): not 0, the bands' horizontal position is the
// angle round the surface's upright axis instead of the front's flat x, so a
// band runs on round the sides and back (kit/skin_pattern.gd works it out so
// a whole number of periods, an even number, fits one round).
uniform float band_turn = 0.0;
// The surface's shape (the head's or the torso's rounded box: half width,
// height and depth in metres and its roundness), from which its facing is
// worked out, so marks keep to the side they belong on.
uniform vec4 surface_shape = vec4(0.3, 0.3, 0.3, 3.0);
// 1: the head, whose marks run on over its top (crown_top below); 0: the torso.
uniform float crown_top = 0.0;

float pattern_cover(float d) {
	float w = max(fwidth(d), 1e-5);
	return clamp(0.5 - d / w, 0.0, 1.0);
}

// Signed distance to polygon `count` points from `first` (Inigo Quilez's sdPolygon).
float pattern_polygon(vec2 p, int first, int count) {
	float d = dot(p - field_points[first], p - field_points[first]);
	float s = 1.0;
	for (int k = 0; k < 8; k++) {
		if (k >= count) break;
		int i = first + k;
		int j = first + (k == 0 ? count - 1 : k - 1);
		vec2 e = field_points[j] - field_points[i];
		vec2 w = p - field_points[i];
		vec2 b = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-8), 0.0, 1.0);
		d = min(d, dot(b, b));
		bool c1 = p.y >= field_points[i].y;
		bool c2 = p.y < field_points[j].y;
		bool c3 = e.x * w.y > e.y * w.x;
		if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) s = -s;
	}
	return s * sqrt(d);
}

// A chubby five point star, point up, radius r (Inigo Quilez's sdStar5, rounded).
float pattern_star(vec2 p, float r) {
	float round_by = r * 0.16;
	r -= round_by;
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = 0.52 * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y) - round_by;
}

// A maple leaf, radius r: five pointed lobes (a long one up, two broad ones
// out to the sides, two small ones low down), deep notches between them, and
// its short stem down between the low lobes.
float pattern_leaf(vec2 p, float r) {
	float a = abs(atan(p.x, p.y + 1e-6));
	float reach = 0.42;
	reach = max(reach, 1.0 - a / 0.78);
	reach = max(reach, 0.92 * (1.0 - abs(a - 1.22) / 0.68));
	reach = max(reach, 0.62 * (1.0 - abs(a - 2.12) / 0.55));
	float d = (length(p) - r * reach) * 0.6;
	vec2 s = p - vec2(0.0, -r * 0.3);
	float stem = length(vec2(s.x, s.y - clamp(s.y, -r * 0.6, 0.0))) - r * 0.06;
	return min(d, stem);
}

float pattern_wave(float u, vec4 rows, float kind) {
	float x = u / max(rows.z, 1e-4) + band_flow;
	if (kind < 1.5) return rows.w * (1.0 - 4.0 * abs(fract(x + 0.25) - 0.5));
	return rows.w * sin(x * 6.28318530718);
}

// The skin's flat marks (fields, bands, the seam) at `p` (surface space, metres
// from its centre), `up` metres up the unrolled surface and `top` how much of
// the top (0 the front and sides, 1 the top) it is on. Stamps are drawn on
// them by pattern_stamps.
vec3 pattern_marks(vec3 p, float up, float top) {
	vec2 uv = vec2(p.x / surface_map.x * 0.5 + 0.5 + skin_drift, (surface_map.y - up) / surface_map.z);
	// Where along the bands: the flat front's own u, or (a turning band) the
	// angle round the body, on the sides, back and over the top alike, so a
	// band runs on round and over with no cut. An even number of periods fit
	// one round, so taking the angle from whichever way keeps it away from
	// atan's jump leaves the same wave and no seam for the derivatives to see.
	float band_u = uv.x;
	if (band_turn > 0.0) {
		float round_by = p.z >= 0.0 ? atan(p.x, p.z + 1e-6) : atan(-p.x, -p.z + 1e-6);
		band_u = 0.5 + round_by * band_turn + skin_drift;
	}
	vec3 c = pattern_base;
	for (int i = 0; i < 4; i++) {
		if (field_info[i].y < 0.5) continue;
		float d = pattern_polygon(uv, int(field_info[i].x + 0.5), int(field_info[i].y + 0.5));
		d += field_info[i].z * sin(uv.x * 9.0 + uv.y * 7.0 + float(i) * 2.1);
		c = mix(c, field_color[i], pattern_cover(d));
	}
	for (int i = 0; i < 4; i++) {
		if (band_style[i].x < 0.5) continue;
		float shift = pattern_wave(band_u, band_rows[i], band_style[i].x);
		float top_edge = band_rows[i].x + shift;
		float bottom_edge = band_rows[i].y + shift;
		c = mix(c, band_color[i], pattern_cover(max(top_edge - uv.y, uv.y - bottom_edge)));
		if (band_style[i].y > 0.0) c = mix(c, band_edge_color[i], pattern_cover(max(top_edge - band_style[i].y - uv.y, uv.y - top_edge)));
	}
	// The seam: a column of small V stitches down the back (on the head,
	// below the top), in a darker shade of the yarn under it (seam_color
	// multiplies the colour there).
	if (seam_half > 0.0) {
		// Only where the surface still runs straight down (not round the head's top or the torso's foot).
		float runs = crown_top > 0.5 ? step(p.y, surface_shape.y * 0.55) : step(-surface_shape.y * 0.8, p.y);
		float behind = p.z < 0.0 && top < 0.5 ? runs : 0.0;
		float step_by = seam_half * 4.0;
		float y = (fract(up / step_by) - 0.5) * step_by;
		float reach = seam_half * 2.4;
		// Each stitch is a V whose arms run from its point at the bottom up to its top corners, the next stitch's point meeting those corners: a chain.
		float arm = reach * (0.5 + y / step_by);
		float v_d = max((abs(abs(p.x) - arm) - seam_half * 0.8) * 0.8, abs(y) - step_by * 0.5);
		c = mix(c, c * seam_color, pattern_cover(v_d) * behind);
	}
	return c;
}

// Stamps over `c`: their placing is in metres on the unrolled surface (`up`),
// seen with surface normal `n`. Marks keep to their side: a front mark fades
// out as the surface turns away from the front (so the front's orthographic
// marks never smear down the sides), a back mark likewise.
vec3 pattern_stamps(vec3 c, vec3 p, vec3 n, float up, float top) {
	vec2 q = vec2(p.x + skin_drift * 2.0 * surface_map.x, up);
	float clear = 1.0;
	if (safe_eyes.z > 0.0) {
		vec2 e = vec2(abs(p.x) - safe_eyes.x, p.y - safe_eyes.y) / safe_eyes.zw;
		clear = mix(1.0, pattern_cover((1.0 - length(e)) * min(safe_eyes.z, safe_eyes.w)), step(0.0, p.z));
	}
	float to_front = smoothstep(0.1, 0.4, n.z);
	float to_back = smoothstep(0.1, 0.4, -n.z);
	for (int i = 0; i < 8; i++) {
		if (stamp_style[i].x < 0.5) continue;
		vec2 s = q - stamp_at[i].xy;
		float t = stamp_at[i].w;
		s = mat2(vec2(cos(t), -sin(t)), vec2(sin(t), cos(t))) * s;
		float d = stamp_style[i].x < 1.5 ? pattern_star(s, stamp_at[i].z) : pattern_leaf(s, stamp_at[i].z);
		float here = stamp_style[i].y > 0.0 ? max(to_front, top) : to_back * (1.0 - top);
		c = mix(c, stamp_color[i], pattern_cover(d) * clear * here);
	}
	return c;
}

// The skin's colour at `p`. The head's top is unrolled (a recipe's v runs on
// over it): the fields and bands go on over the top in rings round its centre
// (the height up the top is the distance in from the rim), which meet the
// sides' own height at the rim, so they run over the top with no cut, one
// continuous blend. Stamps keep their own unrolling (front to back over the
// top): where it jumps by most of the head (the sides and back) the two sets
// of stamps are blended as colours, so a front star is never a sliver on the
// back.
vec3 pattern_color(vec3 p) {
	vec3 n = sign(p) * pow(abs(p) / surface_shape.xyz, vec3(surface_shape.w - 1.0)) / surface_shape.xyz;
	n /= max(length(n), 1e-6);
	if (crown_top < 0.5) return pattern_stamps(pattern_marks(p, p.y, 0.0), p, n, p.y, 0.0);
	float facing_up = p.y > 0.0 ? smoothstep(0.55, 0.85, n.y) : 0.0;
	float rim = pow(pow(abs(p.x) / surface_shape.x, surface_shape.w) + pow(abs(p.z) / surface_shape.z, surface_shape.w), 1.0 / surface_shape.w);
	float ring = surface_shape.y + surface_shape.z * max(0.0, 1.0 - rim);
	vec3 c = pattern_marks(p, mix(p.y, ring, facing_up), facing_up);
	float on_top = surface_shape.y + max(0.0, surface_shape.z - p.z);
	float apart = smoothstep(0.10, 0.25, on_top - p.y);
	vec3 swept = pattern_stamps(c, p, n, mix(p.y, on_top, facing_up), facing_up);
	vec3 front = pattern_stamps(c, p, n, p.y, 0.0);
	vec3 crown = pattern_stamps(c, p, n, on_top, 1.0);
	// The stamps' handover is a narrow, crisp step (not the whole ramp), so crown stamps stay as sharp as the rest.
	float handover = p.y > 0.0 ? smoothstep(0.68, 0.72, n.y) : 0.0;
	return mix(swept, mix(front, crown, handover), apart);
}
