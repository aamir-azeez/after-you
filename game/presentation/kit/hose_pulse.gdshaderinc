// The bright pulse that runs down every hose run (hose_run.gdshader, hose_fx.gdshader):
// a short sharp front and a short tail, one every PULSE_PERIOD seconds, thinning into the
// fog as it goes. `share` is the run's own share of the cycle (0 to 1) so the runs do not
// all pulse together. u is metres along the run; clock is the world's, never TIME.
const float PULSE_PERIOD = 4.5;
const float PULSE_REACH = 12.0;

float hose_pulse(float u, float share, float clock) {
	float head = fract(clock / PULSE_PERIOD + share) * PULSE_REACH;
	float d = head - u;
	float s = d < 0.0 ? d * 4.5 : d * 1.35;
	return exp(-s * s) * mix(1.0, 0.12, smoothstep(1.5, 10.5, u));
}
