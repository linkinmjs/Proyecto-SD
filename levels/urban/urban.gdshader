shader_type spatial;
// COLOR viene en lineal. UV lleva metal y emisión. El grano queda anclado al objeto.
varying vec3 local;
varying vec3 face;

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	local = VERTEX;
	face = abs(NORMAL);
}

void fragment() {
	vec2 p = face.y > 0.72 ? local.xz : vec2(face.x > face.z ? local.z : local.x, local.y);
	vec2 cell = floor(p * 16.0);
	float grit = grain(cell) - 0.5;
	float stains = grain(floor(p * vec2(3.0, 0.45))) - 0.5;
	float wear = 1.0 + 0.16 * stains + 0.19 * grit * (1.0 - smoothstep(12.0, 38.0, length(VERTEX)));
	float chunks = grain(floor(p * 4.4)) * 0.65 + grain(floor(p * 2.3)) * 0.35;
	float damp = 0.60 + 0.40 * smoothstep(0.0, 0.78, local.y + 0.38 * grit);
	// Revoque desgastado por paños. La luz de las ventanas queda limpia.
	wear *= 1.0 - step(0.81, chunks + 0.20 * grit) * (0.26 + 0.13 * stains)
			* (1.0 - face.y) * (1.0 - smoothstep(15.0, 45.0, length(VERTEX))) * (1.0 - min(1.0, UV.x + UV.y));
	ALBEDO = COLOR.rgb * wear * mix(damp, 1.0, face.y);
	ROUGHNESS = mix(0.93, 0.46, UV.x);
	METALLIC = UV.x * 0.56;
	EMISSION = COLOR.rgb * UV.y * 22.0;
}
