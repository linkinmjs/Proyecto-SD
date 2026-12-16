shader_type spatial;
// Pozo de los terrenos (ver GroundLook): un vacío oscuro con bruma que se mueve despacio. La cara
// de arriba no muestra una superficie sino lo que se vería a través de ella: capas de bruma a
// distintas profundidades (por eso se corren entre sí al moverse) que se pierden en el negro. Los
// costados y el interior son oscuros. De lejos se aclara hacia un gris iluminado como un piso,
// para llegar al horizonte sin un borde negro.
// Opaco, sin transparencia ni niebla: es lo más barato, y el abismo puede ocupar media pantalla.
// Sin descartar caras, para que desde adentro la caja se vea negra y no hueca. Sin sombras: la luz
// no las usa (una sombra encima delataría que la bruma es una tapa) y así tampoco se calculan.
render_mode cull_disabled, shadows_disabled;

#include "res://levels/blocks/ground_noise.gdshaderinc"

// Gris de la bruma, y cuánto toma del color del sol o la luna (0, nada; 1, todo)
uniform vec3 haze_color : source_color = vec3(0.26, 0.26, 0.27);
uniform float light_tint = 0.35;
// Qué tan rápido se apaga la bruma al mirar más hacia abajo: más chico, más negro
uniform float light_depth = 0.06;
// Cuánto aclaran y oscurecen los jirones
uniform float mist_amount = 1.0;
// Profundidad de la primera capa bajo la cara de arriba (m) y cuántas veces más honda es cada una
uniform float first_depth = 4.0;
uniform float depth_step = 2.4;
// Ancho de los jirones (m), cuánto se estiran a lo largo de la deriva y la deriva (m/s)
uniform float wisp_size = 6.0;
uniform float stretch = 2.2;
uniform vec2 drift = vec2(0.15, 0.06);
// La bruma lejana, iluminada como un piso, y a qué distancia tapa dos tercios (m). Más clara, de
// noche el horizonte brilla; más oscura, queda un borde contra el cielo
uniform vec3 aerial_color : source_color = vec3(0.35, 0.35, 0.35);
uniform float aerial_distance = 500.0;

// Con tres capas ya no se nota nada que se repita
const int LAYERS = 3;
// Lo que sube la cara de abajo (m): apoyada en el piso, desde adentro peleaba con él y se veía un
// tajo de luz
const float FLOOR_LIFT = 0.01;

varying vec3 world_position;
// Planas: son iguales en toda la cara, y así no pierden precisión en una caja de kilómetros
varying flat vec3 world_normal;
varying flat float top_height;
// La bruma ya calculada, para iluminarla en light()
varying vec3 haze;

// Un número de 0 a 1 por punto, con enteros: el de ground_noise (con fract) da saltos sueltos en
// algunas esquinas de la grilla, que de lejos se ven como astillas
float pit_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	return float(((q.x ^ q.y) * 1597334673u) >> 8u) / 16777216.0;
}

float pit_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 u = smoothstep(0.0, 1.0, p - i);
	return mix(mix(pit_hash(i), pit_hash(i + vec2(1.0, 0.0)), u.x),
			mix(pit_hash(i + vec2(0.0, 1.0)), pit_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Como ground_fbm, con el hash de arriba
float pit_fbm(vec2 p) {
	return pit_noise(p) * 0.65 + pit_noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1 + 7.3) * 0.35;
}

// Jirones estirados a lo largo de `along` y torcidos con ruido, para que no queden rectos ni se
// note una grilla. Rondan el 0 y se apagan antes de medir pocos píxeles, donde titilarían.
float wisps(vec2 p, vec2 along, float size, float pixel) {
	vec2 q = vec2(dot(p, along) / stretch, dot(p, vec2(-along.y, along.x))) / size;
	q.y += (pit_noise(q * 0.35 + 5.0) - 0.5) * 2.0;
	float mist = (smoothstep(0.25, 0.75, pit_fbm(q)) - 0.5) * ground_detail(size, pixel);
	float fine = (pit_noise(q * 3.7 + 11.0) - 0.5) * ground_detail(size / 3.7, pixel);
	return mist + fine * 0.35;
}

void vertex() {
	// Los vértices de una caja están a media altura del centro: la cara de arriba, a +mitad
	top_height = (MODEL_MATRIX * vec4(0.0, abs(VERTEX.y), 0.0, 1.0)).y;
	VERTEX.y += NORMAL.y < -0.5 ? FLOOR_LIFT : 0.0;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// El rayo sale de la pantalla y el punto de la cara de arriba, de cortarlo con su plano: en
	// triángulos de cientos de metros la posición interpolada pierde precisión y la bruma lejana
	// se ve en franjas
	vec4 clip = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * (clip.xyz / clip.w));
	bool top = world_normal.y > 0.5 && ray.y < 0.0;
	vec3 hit = CAMERA_POSITION_WORLD + ray * (top_height - CAMERA_POSITION_WORLD.y) / min(ray.y, -0.0001);
	// Los costados se ven como mirando derecho hacia abajo: oscuros y sin bruma
	float down = top ? -ray.y : 1.0;
	float mist = 0.0;
	for (int k = 0; k < LAYERS; k++) {
		// Cada capa, más honda, más grande, más tenue y corriendo hacia otro lado
		float layer = float(k);
		float depth = first_depth * pow(depth_step, layer);
		// Al ras el cruce con la capa se va muy lejos: más allá ya no hay detalle, y así el número
		// no pierde precisión
		vec2 p = hit.xz + ray.xz * min(depth / max(down, 0.001), 4000.0);
		float size = wisp_size * (1.0 + layer * 0.6);
		float angle = layer * 0.9;
		vec2 along = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * normalize(drift);
		float pixel = length(fwidth(p));
		mist += wisps(p - along * length(drift) * TIME, along, size, pixel) * pow(0.6, layer);
	}
	// Mirando hacia abajo vuelve casi nada de luz; al ras, más: eso da la profundidad. La bruma
	// multiplica, así no llega al negro ni al blanco.
	float glow = 1.0 / (1.0 + down / light_depth);
	vec3 color = haze_color * glow * (top ? exp(mist * mist_amount) : 1.0);
	// De lejos todo se pierde en una bruma gris, como el aire sobre un piso lejano: si no, el borde
	// de la caja quedaría negro contra el cielo. Por dentro, la caja es negra.
	vec3 surface = top ? hit : world_position;
	float distance = length(surface - CAMERA_POSITION_WORLD);
	float aerial = FRONT_FACING ? 1.0 - exp(-pow(distance / aerial_distance, 2.0)) : 0.0;
	haze = FRONT_FACING ? color * (1.0 - aerial) : vec3(0.0);
	// La normal de un piso en todas las caras, para la bruma lejana, y nada de reflejos del cielo
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	ALBEDO = aerial_color * aerial;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	// Con el color del sol o la luna, desaturado: sigue al día y a la noche sin tomar el azul del
	// cielo. La bruma cercana brilla igual desde cualquier ángulo; la lejana, como un piso.
	vec3 light = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_tint);
	DIFFUSE_LIGHT += light * max(dot(NORMAL, LIGHT), 0.0) / PI;
	SPECULAR_LIGHT += haze * light / PI;
}
