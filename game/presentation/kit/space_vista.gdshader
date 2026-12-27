shader_type sky;
// The sky of a space level (content/dressing/skies.gd): a soft three-colour gradient, never plain black, with one weather of
// its own (aurora curtains, a river of stars, the inside of a glowing shell), banks of round toy clouds, a warm glow behind
// the big far thing (kit/far_sky.gd) and the game's own stars. It stands in for space_backdrop.gdshader and takes the same
// moving uniforms from kit/space_backdrop.gd: everything moves with `clock`, never TIME, and shifts with the camera by its
// own share of `parallax`. The sky shades only pixels nothing in the world covers.

uniform vec3 high_color : source_color = vec3(0.2, 0.2, 0.4);
uniform vec3 middle_color : source_color = vec3(0.6, 0.4, 0.6);
uniform vec3 low_color : source_color = vec3(1.0, 0.8, 0.7);
// Where the middle colour sits, in screen heights from the centre, y down.
uniform float middle = 0.0;
uniform vec3 star_color : source_color = vec3(1.0, 0.95, 0.85);
// The share of the usual stars, and how bright they are.
uniform float star_share = 1.0;
uniform float star_light = 1.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.8, 0.6);
// The glow: x, y (down), how far it reaches, how strong.
uniform vec4 glow_at = vec4(0.0, 0.0, 0.5, 0.0);
// Cloud banks: 0 none, else 1; their top (y down), their lit and shaded colours.
uniform float clouds = 0.0;
uniform float cloud_top = 0.28;
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_dark : source_color = vec3(0.7);
// 0 none, 1 aurora, 2 star river, 3 shell.
uniform int weather = 0;
uniform vec3 weather_a : source_color = vec3(0.6, 1.0, 0.7);
uniform vec3 weather_b : source_color = vec3(0.5, 0.7, 1.0);
// The shell: its mouth's middle (y down), its width, and the wall's lit and deep colours are weather_a and weather_b.
uniform vec3 mouth = vec3(0.0, 0.0, 0.5);
uniform float clock = 0.0;
uniform vec2 parallax = vec2(0.0);
uniform vec2 buffer_size = vec2(1920.0, 1080.0);
// 0 on Low: half the faint stars, one cloud bank, no weather detail.
uniform float detail = 1.0;
uniform float shooting = 1.0;

const float SHOOT_EVERY = 11.0;
const float SHOOT_LENGTH = 0.9;
const int BANKS = 3;

vec3 hash32(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec4 star_cell(vec2 q, float on) {
	vec3 h = hash32(floor(q));
	if (h.z > on) return vec4(0.0, 0.0, 9.0, 0.0);
	return vec4(h.xy, length(fract(q) - 0.25 - 0.5 * h.xy), 1.0);
}

// A round cloud bank whose tops ride along `base`: x how much covers, y how lit.
vec2 bank(vec2 q, float base, float size, float seed) {
	float u = q.x / size;
	float cell = floor(u);
	vec2 found = vec2(0.0);
	for (int k = -1; k <= 1; k++) {
		float c = cell + float(k);
		float h = hash11(c + seed);
		float r = 0.55 + 0.42 * h;
		vec2 d = vec2(u - c - 0.5 - 0.2 * (hash11(c + seed + 40.0) - 0.5), (q.y - base) / size + 0.1 - 0.35 * h);
		float off = length(d);
		float cover = 1.0 - smoothstep(r - 0.035, r, off);
		if (cover > 0.0) {
			// Lit along the top, sinking into the bank's own shade.
			float lit = smoothstep(0.25, 1.0, -d.y / r - 0.35 * d.x / r) * smoothstep(0.2, 0.9, off / r) + 0.35 * smoothstep(0.6, -0.4, d.y);
			found = vec2(max(found.x, cover), mix(found.y, lit, cover));
		}
	}
	found.x = max(found.x, smoothstep(base + size * 0.25, base + size * 0.35, q.y));
	return found;
}

vec3 aurora(vec3 col, vec2 p) {
	float light = 0.0;
	vec3 tint = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float line = -0.10 + 0.13 * fi + 0.085 * sin(p.x * (1.5 + 0.4 * fi) + clock * (0.05 + 0.02 * fi) + fi * 2.1) + 0.03 * sin(p.x * 4.7 - clock * 0.09 + fi);
		float up = line - p.y;
		float body = smoothstep(-0.012, 0.03, up) * exp(-max(up, 0.0) * (4.2 + fi));
		float folds = 0.66 + 0.34 * sin(p.x * (17.0 + 5.0 * fi) + 2.6 * sin(p.x * 3.1 + clock * 0.13 + fi) + clock * 0.1);
		float one = body * folds * (0.75 - 0.16 * fi);
		tint += mix(weather_a, weather_b, clamp(up * 3.2 + 0.18 * fi, 0.0, 1.0)) * one;
		light += one;
	}
	return light > 0.001 ? mix(col, tint / light, clamp(light, 0.0, 0.82)) : col;
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = middle_color;
	} else {
		float aspect = buffer_size.x / buffer_size.y;
		vec2 p = (FRAGCOORD.xy - 0.5 * buffer_size) / buffer_size.y;
		vec2 shift = vec2(parallax.x, -parallax.y);
		float y = p.y + 0.02 * sin(p.x * 1.7 + 0.6);
		vec3 col = y < middle ? mix(high_color, middle_color, smoothstep(-0.55, middle, y)) : mix(middle_color, low_color, smoothstep(middle, 0.5, y));
		float hush = star_light;

		if (weather == 2) {
			// A river of stars across the sky, brighter down its middle, with soft darker islands in it.
			vec2 r = p + shift * 0.08;
			vec2 along = vec2(r.x * 0.94 - r.y * 0.34, r.y * 0.94 + r.x * 0.34);
			float bend = along.y + 0.07 * sin(along.x * 2.3 + 0.7) + 0.02 * sin(along.x * 6.1);
			float river = exp(-bend * bend * 34.0);
			float isles = 0.5 + 0.5 * sin(along.x * 7.0 + 3.0 * sin(bend * 9.0)) * sin(bend * 21.0 + along.x * 3.0);
			col = mix(col, mix(weather_b, weather_a, river), river * (0.42 + 0.26 * isles));
			hush *= 1.0 + 1.3 * river;
		} else if (weather == 1) {
			col = aurora(col, p + shift * 0.07);
		}

		vec2 from_glow = p + shift * 0.03 - glow_at.xy;
		float glow = exp(-dot(from_glow, from_glow) / (glow_at.z * glow_at.z));
		col = mix(col, glow_color, clamp(glow * glow_at.w, 0.0, 1.0));

		// The stars: faint tiny ones, and a few big soft ones that twinkle.
		vec4 tiny = star_cell((p + shift * 0.05) * 30.0, mix(0.22, 0.45, detail) * star_share);
		float light = tiny.w * (1.0 - smoothstep(0.02, 0.075, tiny.z)) * (0.25 + 0.4 * tiny.x);
		vec4 big = star_cell((p + shift * 0.08) * 6.5, 0.4 * star_share);
		float twinkle = 0.6 + 0.4 * sin(clock * (0.5 + 0.7 * big.y) + big.x * 6.2832);
		light += big.w * ((1.0 - smoothstep(0.018, 0.05, big.z)) + exp(-big.z * big.z * 130.0) * 0.4) * twinkle;
		light *= hush;
		if (shooting > 0.5) {
			float slot = floor(clock / SHOOT_EVERY);
			float t = clock - slot * SHOOT_EVERY;
			if (t < SHOOT_LENGTH && hash11(slot) > 0.3) {
				float side = hash11(slot + 11.0) > 0.5 ? 1.0 : -1.0;
				vec2 way = normalize(vec2(side, 0.42));
				float u = t / SHOOT_LENGTH;
				vec2 rel = p - vec2(side * -(0.15 + 0.5 * hash11(slot + 5.0)) * aspect * 0.5, -0.42 + 0.18 * hash11(slot + 9.0)) - way * 0.55 * u;
				float along = dot(rel, -way);
				float across = abs(dot(rel, vec2(-way.y, way.x)));
				light += step(0.0, along) * (1.0 - smoothstep(0.0, 0.16, along)) * (1.0 - smoothstep(0.0014, 0.005, across)) * sin(3.14159 * u) * 1.2;
			}
		}
		col = mix(col, star_color, clamp(light, 0.0, 1.0));

		if (clouds > 0.5 && p.y > cloud_top - 0.2) {
			for (int i = 0; i < BANKS; i++) {
				if (detail < 0.5 && i != 1) continue;
				float near = float(i) / float(BANKS - 1);
				vec2 q = vec2(p.x + shift.x * (0.08 + 0.09 * near) + clock * (0.0016 + 0.0016 * near), p.y + shift.y * (0.08 + 0.09 * near));
				vec2 puff = bank(q, cloud_top + 0.115 * float(i), 0.13 + 0.07 * near, 17.0 * float(i));
				vec3 body = mix(mix(cloud_dark, cloud_lit, puff.y), col, 0.42 * (1.0 - near));
				col = mix(col, body, puff.x);
			}
		}

		if (weather == 3) {
			// Inside a great shell: the mouth lets the sky in, and the wall winds round it in soft ribs, bright at the lip.
			vec2 q = (p + shift * 0.12 - mouth.xy) * vec2(0.86, 1.0);
			float turn = atan(q.y, q.x);
			float r = length(q) / mouth.z;
			r *= 1.0 + 0.05 * sin(turn * 2.0 + 0.8) + 0.02 * sin(turn * 5.0);
			float wall = smoothstep(0.985, 1.0, r);
			float wind = log(max(r, 0.05)) * 4.2 - turn * 0.159155 * 2.0;
			float rib = fract(wind);
			float ridge = smoothstep(0.0, 0.62, rib) * (1.0 - smoothstep(0.86, 1.0, rib));
			float deep = clamp((r - 1.0) / 1.9, 0.0, 1.0);
			vec3 inner = mix(weather_a, weather_b, smoothstep(0.0, 1.0, deep));
			inner *= 0.80 + 0.26 * ridge;
			// A pearly sheen that wanders, and the glow of the mouth on the lip.
			inner += 0.05 * vec3(sin(wind * 2.0 + clock * 0.12), sin(wind * 2.0 + 2.1), sin(wind * 2.0 + 4.2 - clock * 0.09)) * (1.0 - deep);
			inner = mix(inner, glow_color, 0.55 * exp(-(r - 1.0) * 7.0));
			vec4 speck = star_cell((p + shift * 0.12) * 9.0 + 31.0, 0.22);
			inner = mix(inner, star_color, speck.w * exp(-speck.z * speck.z * 160.0) * (0.35 + 0.35 * sin(clock * (0.6 + speck.y) + speck.x * 6.2832)));
			col = mix(col, inner, wall);
		}
		// A whisper of grain, so the long soft gradients never show steps.
		COLOR = col + (hash32(FRAGCOORD.xy).x - 0.5) * 0.006;
	}
}
