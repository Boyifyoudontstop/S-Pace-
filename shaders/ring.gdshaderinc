// Shared by ring.gdshader (draws the rings) and gasgiant.gdshader (ring shadow on the planet).
// r = radius in units of the planet radius. Rings span RING_IN..RING_OUT.
const float RING_IN = 1.35;
const float RING_OUT = 2.5;
float ring_density(float r) {
	float u = clamp((r - RING_IN) / (RING_OUT - RING_IN), 0.0, 1.0);
	float edge = smoothstep(0.0, 0.025, u) * smoothstep(1.0, 0.96, u);
	float d = 0.16;                                              // dusty C ring
	d = mix(d, 0.82, smoothstep(0.13, 0.17, u));                 // bright B ring
	d = mix(d, 0.04, smoothstep(0.50, 0.52, u));                 // Cassini-like division
	d = mix(d, 0.58, smoothstep(0.575, 0.60, u));                // A ring
	d *= 1.0 - 0.9 * smoothstep(0.012, 0.0, abs(u - 0.82));      // narrow gap
	d *= 1.0 - 0.7 * smoothstep(0.02, 0.0, abs(u - 0.33));
	d *= 1.0 - smoothstep(0.88, 0.9, u) * 0.9;                   // A ring ends...
	d += 0.35 * smoothstep(0.012, 0.0, abs(u - 0.94));           // ...thin bright F ring
	float w = fwidth(u);
	float a1 = 1.0 - smoothstep(0.0006, 0.002, w);
	float a2 = 1.0 - smoothstep(0.002, 0.006, w);
	float fine = 0.85 + a1 * (0.3 * (vnoise(vec3(u * 520.0, 1.0, 2.0)) - 0.5)) + 0.18 * (vnoise(vec3(u * 90.0, 4.0, 7.0)) - 0.5);
	fine *= 1.0 + a2 * 0.15 * (sin(u * 900.0 + sin(u * 37.0) * 4.0) - 0.3);
	return clamp(d * fine * 1.2, 0.0, 1.0) * edge;
}
