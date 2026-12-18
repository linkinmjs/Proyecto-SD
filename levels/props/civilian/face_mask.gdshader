shader_type spatial;
render_mode cull_disabled;
// La propia cabeza es un mosaico opaco. Ningún ángulo de la cámara, ni siquiera
// las vistas laterales de la lente FPV, puede revelar rasgos por debajo.
varying vec2 offset;

void vertex() {
	offset = (MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xy;
}

float noise_at(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.113, 0.119, 0.097));
	p += dot(p, p.yzx + 31.34);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 cell = floor(offset * 23.0 + vec2(0.5));
	float tone = floor(noise_at(cell) * 5.0) * 0.25;
	ALBEDO = mix(vec3(0.012, 0.011, 0.01), vec3(0.5, 0.4, 0.31), tone);
	ROUGHNESS = 1.0;
}
