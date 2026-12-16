shader_type spatial;
// Los cascotes de los escombros (ver GroundLook): un MultiMesh con el color en el de la instancia.
// Cada cascote se hunde en la capa a una distancia que depende de su tamaño: de lejos, los chicos
// serían puntitos que titilan.
render_mode world_vertex_coords;

// A cuántas veces su tamaño se empieza a hundir un cascote, y a cuántas ya no se ve
uniform float fade_from = 200.0;
uniform float fade_to = 350.0;

void vertex() {
	// Con world_vertex_coords, VERTEX ya está en el mundo. La cámara es la principal también al
	// dibujar las sombras, así un cascote no pierde la sombra antes que el dibujo.
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float far = smoothstep(size * fade_from, size * fade_to, distance(center, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	VERTEX = mix(VERTEX, center, far);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.3;
}
