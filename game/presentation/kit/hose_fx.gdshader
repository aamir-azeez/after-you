shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://presentation/kit/hose_pulse.gdshaderinc"
// The glow of a hose run (kit/hose_run.gd): added light that draws over the fog sheet
// (render_priority 1), so what the pipes do shows through the fog. Camera-facing cards of three
// kinds, one mesh for the whole run:
//   a halo round a window, always lit a little and brighter as the pulse passes
//   a soft pulse card every metre or so, dark until the pulse passes
//   a drip that falls from the sag between stakes, splashes on the water and waits
// Vertex data: VERTEX the card centre, UV its corner (-1 to 1; float, as the rest are not),
//   COLOR.r the run share of the pulse cycle (a drip: its own share of its cycle)
//   COLOR.g the card size over 2 (m), COLOR.b how bright a light is on its own (0 to 1),
//   COLOR.a the run glow over 1.2,
//   UV2.x metres along the run, UV2.y how far a drip falls (m; 0 on a light).
// Nothing here reads TIME: `clock` is the world, so a held world shows a still glow.

uniform float clock = 0.0;
uniform float gain = 1.0;
uniform float drip_rate = 0.19;
uniform vec3 glow_color : source_color = vec3(0.62, 0.86, 0.48);
uniform vec3 drip_color : source_color = vec3(0.75, 0.9, 0.95);

varying float v_alpha;
varying vec3 v_tint;
varying float v_drop;

void vertex() {
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float size = COLOR.g * 2.0;
	vec2 corner = UV;
	vec3 centre = VERTEX;
	v_drop = UV2.y > 0.0 ? 1.0 : 0.0;
	if (UV2.y <= 0.0) {
		float pulse = hose_pulse(UV2.x, COLOR.r, clock);
		float strength = COLOR.a * 1.2 * gain;
		v_alpha = (COLOR.b * (0.4 + 0.6 * gain) + (COLOR.b > 0.1 ? 0.45 : 0.7) * pulse) * strength;
		v_tint = glow_color;
		v_alpha = min(v_alpha, 0.7);
		size *= 0.85 + 0.2 * pulse;
	} else {
		float life = fract(clock * drip_rate + COLOR.r);
		v_tint = drip_color;
		if (life < 0.22) {
			float fall = life / 0.22;
			centre.y -= UV2.y * fall * fall;
			corner.y *= 2.4;
			v_alpha = 0.9 * smoothstep(0.0, 0.1, fall);
		} else if (life < 0.45) {
			float splash = (life - 0.22) / 0.23;
			centre.y -= UV2.y;
			size *= 1.0 + splash * 3.5;
			corner.y *= 0.35;
			v_alpha = 0.45 * (1.0 - splash);
		} else {
			v_alpha = 0.0;
		}
	}
	VERTEX = centre + (right * corner.x + up * corner.y) * size;
}

void fragment() {
	float d = length(UV);
	float soft = v_drop > 0.5 ? smoothstep(1.0, 0.3, d) : pow(smoothstep(1.0, 0.0, d), 2.0);
	ALBEDO = v_tint;
	ALPHA = clamp(v_alpha * soft, 0.0, 1.0);
}
