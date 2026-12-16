shader_type spatial;
// Las matas del pasto (ver GroundLook): un MultiMesh con una mata por instancia, el color en el de
// la instancia y en UV.y la altura en la brizna (0 la raíz, 1 la punta).
render_mode cull_disabled, world_vertex_coords;

// Cuánto se corre la punta con el viento (m), qué tan rápido y qué tan largas son las ráfagas (m)
uniform float wind_strength = 0.035;
uniform float wind_speed = 1.3;
uniform float gust_size = 6.0;
uniform vec2 wind_direction = vec2(0.8, 0.6);
// Distancia a la que las matas se achican hasta desaparecer: de lejos son puntitos que titilan
uniform float fade_from = 28.0;
uniform float fade_to = 42.0;
uniform float root_shade = 0.55;

void vertex() {
	// Con world_vertex_coords, VERTEX ya está en el mundo; el origen de la instancia es la mata
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = dot(root.xz, wind_direction) / gust_size - TIME * wind_speed;
	float sway = (sin(phase) * 0.6 + sin(phase * 2.3 + root.x) * 0.4) * 0.5 + 0.5;
	VERTEX.xz += normalize(wind_direction) * sway * wind_strength * UV.y * UV.y;
	float keep = 1.0 - smoothstep(fade_from, fade_to, distance(root, CAMERA_POSITION_WORLD));
	VERTEX = mix(root, VERTEX, keep);
}

void fragment() {
	// Iluminadas como el piso: con la normal de cada brizna, las de frente y las de espaldas
	// cambiarían mucho de tono y la mata parecería ruido
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = COLOR.rgb * mix(root_shade, 1.0, UV.y);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
