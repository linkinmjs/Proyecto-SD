shader_type spatial;
// Agua de los terrenos (ver GroundLook): azul translúcido con ondas suaves. Las ondas solo tuercen
// la normal y aclaran las crestas (la caja es plana), y se apagan de lejos, donde titilarían.
// Transparencia común, sin leer la pantalla ni la profundidad: es lo más barato.

#include "res://levels/blocks/ground_noise.gdshaderinc"

// Azul y no turquesa: el turquesa es el de los bordes con grind
uniform vec3 water_color : source_color = vec3(0.03, 0.15, 0.32);
uniform vec3 crest_color : source_color = vec3(0.3, 0.48, 0.7);
// Mirando hacia abajo se ve el piso; al ras, casi nada
uniform float alpha_down = 0.82;
uniform float alpha_grazing = 0.96;
// De lejos tampoco (m): ahí ya no hay ondas, y el agua con el piso de abajo parecería una pieza
// azul con grilla
uniform float clear_distance = 12.0;
uniform float opaque_distance = 35.0;
// Poco reflejo y nada espejado: un brillo del sol concentrado se vuelve un fogonazo con el glow,
// y el reflejo de un atardecer lo volvería violeta
uniform float roughness = 0.45;
uniform float specular = 0.3;
// Largo de onda (m), cuánto inclinan la normal y a qué velocidad corren (m/s)
uniform float wave_size = 0.45;
uniform float wave_strength = 0.3;
uniform float wave_speed = 0.12;
// Tamaño de las zonas de agua más quieta y más movida (m)
uniform float calm_size = 2.5;
// Cuánto aclaran y oscurecen las ondas el color, como si las iluminara una luz de costado: así
// se ven con cualquier cielo
uniform float ripple_shade = 1.2;
uniform float crest_amount = 0.35;

varying vec3 world_position;
varying vec3 world_normal;

// Ondas que corren hacia `direction`: un seno con las crestas torcidas por ruido, así no quedan
// rectas ni se nota una grilla. En x la altura (de -1 a 1), en yz la pendiente sobre el número
// de onda (de -1 a 1 en una onda derecha).
vec3 ripples(vec2 p, vec2 direction, float size, float pixel) {
	const float BEND = 9.0;
	const float BEND_SIZE = 2.5;
	float k = TAU / size;
	vec3 bend = ground_noise_slope(p / (size * BEND_SIZE));
	float phase = (dot(p, direction) - TIME * wave_speed) * k + bend.x * BEND;
	vec2 slope = cos(phase) * (direction + bend.yz * BEND / (size * BEND_SIZE * k));
	return vec3(sin(phase), slope) * ground_detail(size, pixel);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = world_position.xz;
	float pixel = length(fwidth(p));
	// Dos familias cruzadas y zonas más quietas, para que no se note un patrón
	float calm = 0.35 + 0.9 * ground_noise(p / calm_size + 2.7);
	vec3 big = ripples(p, vec2(0.8, 0.6), wave_size, pixel) * calm;
	vec3 small = ripples(p + 9.1, vec2(-0.45, 0.893), wave_size * 0.6, pixel) * calm;
	vec2 slope = (big.yz + small.yz * 0.6) * wave_strength;
	vec3 n = ground_top_normal(world_normal, normalize(vec3(-slope.x, 1.0, -slope.y)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// Solo las ondas grandes: con las dos, las crestas se cruzan en una grilla de puntos
	float crest = smoothstep(0.7, 1.0, big.x) * crest_amount * smoothstep(0.5, 0.9, world_normal.y);
	vec3 color = water_color * clamp(1.0 + dot(n.xz, vec2(0.6, 0.8)) * ripple_shade, 0.6, 1.5);
	ALBEDO = mix(color, crest_color, crest);
	float far = smoothstep(clear_distance, opaque_distance, length(VERTEX));
	ALPHA = mix(alpha_down, alpha_grazing, max(grazing, far));
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
