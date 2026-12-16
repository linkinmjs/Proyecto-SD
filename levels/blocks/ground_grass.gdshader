shader_type spatial;
// Pasto de los terrenos (ver GroundLook): verde apagado de yuyo de ciudad, con manchas secas, matas
// más oscuras y algo de tierra. Las matas con volumen las pone GroundLook encima.

#include "res://levels/blocks/ground_noise.gdshaderinc"

uniform vec3 green : source_color = vec3(0.2, 0.26, 0.1);
uniform vec3 dry : source_color = vec3(0.3, 0.3, 0.16);
uniform vec3 dark : source_color = vec3(0.11, 0.16, 0.07);
uniform vec3 dirt : source_color = vec3(0.24, 0.2, 0.15);
// Tamaño de cada mancha, en metros
uniform float dry_size = 5.0;
uniform float clump_size = 0.18;
uniform float dirt_size = 1.5;
uniform float grain_size = 0.05;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = ground_uv(world_position, world_normal);
	float pixel = length(fwidth(p));
	vec3 color = mix(green, dry, smoothstep(0.52, 0.75, ground_fbm(p / dry_size)) * 0.65);
	// Matas: una mancha por celda, de bordes blandos y cada una con su tono. Lo chico se lleva a
	// su promedio de lejos, que es cuando titilaría.
	vec3 cell = ground_cells(p / clump_size + 3.1);
	float clumps = (1.0 - smoothstep(0.05, 0.55, cell.x)) * cell.z;
	color = mix(color, dark, mix(0.25, clumps, ground_detail(clump_size, pixel)) * 0.5);
	color = mix(color, dirt, smoothstep(0.68, 0.8, ground_fbm(p / dirt_size + 11.7)) * 0.45);
	float grain = mix(0.5, ground_noise(p / grain_size), ground_detail(grain_size, pixel));
	ALBEDO = color * (0.8 + 0.4 * grain);
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
}
