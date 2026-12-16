shader_type spatial;
// Escombros de los terrenos (ver GroundLook): polvo de hormigón con manchas de ladrillo molido,
// grava y huecos oscuros. La grava inclina la luz para cualquier lado, así se ve rugoso sin una
// textura de normales. Los cascotes que sobresalen los pone GroundLook encima.

#include "res://levels/blocks/ground_noise.gdshaderinc"

uniform vec3 dust : source_color = vec3(0.29, 0.285, 0.27);
uniform vec3 brick_dust : source_color = vec3(0.31, 0.24, 0.21);
uniform vec3 hollow : source_color = vec3(0.13, 0.125, 0.12);
// Tamaño de las manchas de ladrillo, de los huecos y de la grava, en metros
uniform float stain_size = 1.8;
uniform float hollow_size = 0.35;
uniform float gravel_size = 0.045;
// Cuánto se inclina la grava
uniform float gravel_tilt = 0.7;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = ground_uv(world_position, world_normal);
	float pixel = length(fwidth(p));
	float show_gravel = ground_detail(gravel_size, pixel);

	vec3 color = mix(dust, brick_dust, smoothstep(0.52, 0.72, ground_fbm(p / stain_size)) * 0.7);
	// Huecos entre los pedazos: manchas oscuras de bordes duros. De lejos, su promedio.
	float hollows = smoothstep(0.62, 0.68, ground_fbm(p / hollow_size + 4.2));
	color = mix(color, hollow, mix(0.12, hollows, ground_detail(hollow_size, pixel)) * 0.8);
	// Grava: cada piedrita con su tono y su inclinación
	float gravel = ground_cells(p / gravel_size + 31.0).z;
	color *= mix(1.0, 0.65 + 0.7 * gravel, show_gravel);
	vec2 tilt = (vec2(fract(gravel * 31.7), fract(gravel * 57.3)) - 0.5) * gravel_tilt * show_gravel;

	vec3 n = ground_top_normal(world_normal, normalize(vec3(tilt.x, 1.0, tilt.y)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = 1.0;
	SPECULAR = 0.3;
}
