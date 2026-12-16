// Ruido hecho a mano para los terrenos (ver GroundLook): sin texturas, así no hay nada que generar
// ni que cargar. Todo va en metros del mundo, para que el dibujo no se estire con la capa.

// Un número de 0 a 1 por punto. Sin seno: da lo mismo en todas las placas de video.
float ground_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Ruido de valor: en x el valor, en yz la pendiente (para las ondas del agua)
vec3 ground_noise_slope(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = ground_hash(i);
	float b = ground_hash(i + vec2(1.0, 0.0));
	float c = ground_hash(i + vec2(0.0, 1.0));
	float d = ground_hash(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
			du * vec2(b - a + k * u.y, c - a + k * u.x));
}

float ground_noise(vec2 p) {
	return ground_noise_slope(p).x;
}

// Dos octavas giradas: el ruido de valor solo, cortado con un umbral, deja ver los cuadrados
float ground_fbm(vec2 p) {
	return ground_noise(p) * 0.65 + ground_noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1 + 7.3) * 0.35;
}

// Celdas de Voronoi: distancia al centro más cercano (x), al segundo (y) y un número al azar
// de la celda más cercana (z). Sirven de pedazos, y la diferencia y - x, de grieta entre pedazos.
vec3 ground_cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 center = o + vec2(ground_hash(i + o), ground_hash(i + o + 19.19)) * 0.8 + 0.1;
			float d = length(center - f);
			if (d < first) {
				second = first;
				first = d;
				id = ground_hash(i + o + 7.7);
			} else if (d < second) {
				second = d;
			}
		}
	}
	return vec3(first, second, id);
}

// Cuánto se puede mostrar un detalle de `size` metros cuando un píxel mide `pixel` metros: se
// apaga antes de ocupar unos pocos píxeles, que es cuando empezaría a titilar al moverse
float ground_detail(float size, float pixel) {
	return 1.0 - smoothstep(size * 0.12, size * 0.4, pixel);
}

// Dónde leer el ruido: en la cara de arriba, x y z del mundo; en los costados, a lo largo del
// costado y en altura, para que no queden rayas
vec2 ground_uv(vec3 world_position, vec3 box_normal) {
	if (abs(box_normal.y) > 0.5) {
		return world_position.xz;
	}
	vec2 along = normalize(vec2(-box_normal.z, box_normal.x) + vec2(0.0001, 0.0));
	return vec2(dot(world_position.xz, along), world_position.y);
}

// La normal (del mundo) a mostrar: la nueva en la cara de arriba, la de la caja en los costados
vec3 ground_top_normal(vec3 box_normal, vec3 top_normal) {
	return normalize(mix(box_normal, top_normal, smoothstep(0.5, 0.9, box_normal.y)));
}
