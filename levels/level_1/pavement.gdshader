shader_type spatial;
// Marcas en metros. El asfalto y el playón se dibujan sobre el mismo suelo continuo.
varying vec2 world;
uniform int layout_id : hint_enum("Barrio", "Patio", "Parada", "Escuela") = 0;

float hash(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float patch(vec2 p) {
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	vec2 i = floor(p);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

// Las curvas de rodadura se unen sobre un único suelo físico.
float path_distance(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = floor(world * 32.0) / 32.0;
	float aa = max(0.01, length(fwidth(world)) * 0.46);
	float grit = mix(hash(floor(world * 32.0)), 0.5, smoothstep(0.045, 0.19, aa));
	float stain = patch(p * 0.38) * 0.7 + patch(p * 1.65) * 0.3;
	float dust = patch(p * 0.19 + 1.72);
	float damp = smoothstep(0.73, 0.93, stain + grit * 0.08);
	float axle = p.x - 0.75 * sin(p.y * 0.29 + 0.68) + 0.38 * sin(p.y * 0.44);
	float center = min(abs(axle) + max(-55.0 - p.y, 0.0), path_distance(p, vec2(-27, -26.5), vec2(17, -26.5)));
	float lane = path_distance(p, vec2(-28, -26.5), vec2(-48, -18));
	lane = min(lane, path_distance(p, vec2(-48, -18), vec2(-51, -32)));
	lane = min(lane, path_distance(p, vec2(-51, -32), vec2(-46, -43)));
	lane = min(lane, path_distance(p, vec2(-46, -43), vec2(0, -48)));
	lane = min(lane, path_distance(p, vec2(-20, -8), vec2(-20, -46)));
	lane = min(lane, path_distance(p, vec2(-21, -4), vec2(-44, -7)));
	lane = min(lane, path_distance(p, vec2(-44, -7), vec2(-48, -18)));
	lane = min(lane, path_distance(p, vec2(-46, -43), vec2(-49, -48)));
	lane = min(lane, path_distance(p, vec2(-49, -48), vec2(-49, -58)));
	lane = min(lane, path_distance(p, vec2(-49, -58), vec2(-44, -63)));
	lane = min(lane, path_distance(p, vec2(-44, -63), vec2(-21, -65)));
	lane = min(lane, path_distance(p, vec2(-21, -65), vec2(-11, -65)));
	lane = min(lane, path_distance(p, vec2(-11, -65), vec2(-9, -48)));
	if (layout_id != 0) {
		center = layout_id == 2 ? abs(p.x) : 1000.0;
		lane = 1000.0;
	}
	vec2 tile = abs(mod(p + vec2(0.4 * mod(floor(p.y / 0.58), 2.0), 0), vec2(0.97, 0.58)) - vec2(0.485, 0.29));
	vec3 asphalt = mix(vec3(0.075, 0.068, 0.059), vec3(0.175, 0.146, 0.113), dust * 0.7);
	vec3 paving = vec3(0.351, 0.283, 0.208) * (0.9 + hash(floor(p * vec2(1.03, 1.72))) * 0.17);
	paving *= 1.0 - 0.26 * line(max(tile.x - 0.485, tile.y - 0.29), 0.008, aa) * (1.0 - smoothstep(0.01, 0.10, aa));
	float erosion = (0.62 - stain) * 0.80 + (0.48 - dust) * 1.76;
	float road = min(center - 4.14, lane - 2.55);
	vec3 paint = mix(asphalt, paving, smoothstep(-0.48, 0.5, road + erosion));
	float mark = line(center - 3.98, 0.044, aa) * smoothstep(0.36, 0.61, stain);
	mark += line(center, 0.060, aa) * step(2.6, mod(p.x + p.y, 5.2)) * smoothstep(0.31, 0.5, dust);
	if (layout_id == 0 && abs(p.y + 22.0) < 0.84 && abs(p.x) < 4.0) {
		mark += step(0.38, fract(p.x)) * smoothstep(0.20, 0.65, stain);
	}
	float sand = smoothstep(0.52, 0.90, dust + stain * 0.27 + grit * 0.09);
	paint = mix(paint, vec3(0.46, 0.356, 0.242), sand * 0.55);
	// Cancha de barrio. La rueda central sigue siendo legible desde la cámara FPV.
	vec2 court = layout_id == 3 ? (p - vec2(0.0, -13.0)) * vec2(10.0 / 11.5, 11.0 / 13.0) : p - vec2(29.5, -26.5);
	vec2 dist = abs(court) - vec2(10.0, 11.0);
	float box = max(dist.x, dist.y);
	if ((layout_id == 0 || layout_id == 3) && box < 0.85) {
		paint = mix(vec3(0.158, 0.077, 0.046), vec3(0.065, 0.138, 0.132), step(box, 0.0));
		mark = max(line(box, 0.085, aa), line(length(court) - 5.3, 0.085, aa));
		mark = max(mark, line(court.y, 0.065, aa) * step(5.3, abs(court.x)));
		mark = max(mark, line(length(vec2(court.x, abs(court.y) - 11.0)) - 3.8, 0.075, aa) * step(box, 0.0));
	}
	paint = mix(paint, vec3(0.62, 0.51, 0.31), clamp(mark, 0.0, 1.0) * smoothstep(0.22, 0.7, grit + stain * 0.5));
	ALBEDO = paint * (0.72 + grit * 0.42 + 0.38 * stain) * (1.0 - 0.48 * damp);
	ROUGHNESS = mix(0.94, 0.39, damp);
}
