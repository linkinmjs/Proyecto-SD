shader_type spatial;
// Grilla de las piezas para bocetar niveles (ver block.gd). La grilla va en coordenadas del mundo,
// como la de los demás materiales greybox: una línea cada medio metro, sin estirarse con la caja.

// Mismos números que Surface.Type
const int WALLRIDE = 1;
const int VERT = 2;
// Igual que Block.SIDE_COS
const float SIDE_COS = 0.7071;
// Ancho de la franja de un borde con grind, en metros a cada lado
const float EDGE_WIDTH = 0.08;

uniform sampler2D plain_grid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float plain_scale = 1.0;
uniform sampler2D wallride_grid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vert_grid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D edge_grid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

// El tipo de cada cara: derecha, izquierda, atrás, frente
uniform ivec4 faces;
uniform float front_from = 0.7071;
// Los bordes marcados, en coordenadas de la pieza
uniform int edge_count = 0;
uniform vec3 edge_from[4];
uniform vec3 edge_to[4];

// Lo que resalta el panel del editor (ver Block.highlight): una cara, o un borde
uniform int hover_face = -1;
uniform bool hover_edge = false;
uniform vec3 hover_from;
uniform vec3 hover_to;
uniform vec3 hover_color : source_color = vec3(1.0);

varying vec3 local_position;
varying vec3 local_normal;
varying vec3 grid_position;
varying vec3 grid_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	grid_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * vec3(1.0, -1.0, 1.0);
	grid_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// La misma cuenta que Block._side_at(): derecha, izquierda, atrás, frente, o -1
int side_at(vec3 n) {
	if (abs(n.x) > SIDE_COS) {
		return n.x > 0.0 ? 0 : 1;
	}
	if (n.z < -SIDE_COS) {
		return 2;
	}
	if (n.y < -SIDE_COS) {
		return -1;
	}
	return n.z > front_from ? 3 : -1;
}

float distance_to_segment(vec3 p, vec3 a, vec3 b) {
	vec3 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	return distance(p, a + ab * t);
}

// Con las derivadas ya calculadas se puede elegir la textura con un if
vec3 grid_color(sampler2D grid, vec3 p, vec3 dx, vec3 dy, vec3 w) {
	vec2 flip = vec2(-1.0, 1.0);
	return textureGrad(grid, p.xy, dx.xy, dy.xy).rgb * w.z
			+ textureGrad(grid, p.xz, dx.xz, dy.xz).rgb * w.y
			+ textureGrad(grid, p.zy * flip, dx.zy * flip, dy.zy * flip).rgb * w.x;
}

void fragment() {
	vec3 p = grid_position;
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 w = pow(abs(normalize(grid_normal)), vec3(4.0));
	w /= w.x + w.y + w.z;

	float to_edge = 1000.0;
	for (int i = 0; i < edge_count; i++) {
		to_edge = min(to_edge, distance_to_segment(local_position, edge_from[i], edge_to[i]));
	}
	int side = side_at(normalize(local_normal));
	int surface = side < 0 ? 0 : faces[side];
	if (to_edge < EDGE_WIDTH) {
		ALBEDO = grid_color(edge_grid, p, dx, dy, w);
	} else if (surface == WALLRIDE) {
		ALBEDO = grid_color(wallride_grid, p, dx, dy, w);
	} else if (surface == VERT) {
		ALBEDO = grid_color(vert_grid, p, dx, dy, w);
	} else {
		ALBEDO = grid_color(plain_grid, p * plain_scale, dx * plain_scale, dy * plain_scale, w);
	}

	bool hovered = hover_edge
			? distance_to_segment(local_position, hover_from, hover_to) < EDGE_WIDTH * 2.0
			: hover_face >= 0 && hover_face == side;
	if (hovered) {
		ALBEDO = mix(ALBEDO, hover_color, 0.7);
		EMISSION = hover_color * 0.3;
	}
}
