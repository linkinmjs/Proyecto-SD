// Pulsing outline: the mesh inflated some pixels along its normals, seen from the inside.

uniform vec4 outline_color : source_color = vec4(1.0, 0.85, 0.0, 1.0);
uniform float outline_width : hint_range(0.0, 10.0) = 2.0;
uniform float pulse_speed : hint_range(0.1, 5.0) = 1.0;

void vertex() {
	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 clip_normal = mat3(PROJECTION_MATRIX) * (mat3(MODELVIEW_MATRIX) * NORMAL);
	vec2 ndir = normalize(clip_normal.xy);
	clip_pos.xy += ndir * outline_width / VIEWPORT_SIZE * clip_pos.w * 2.0;
	POSITION = clip_pos;
}

void fragment() {
	float pulse = (sin(TIME * pulse_speed * TAU) + 1.0) * 0.5;
	ALBEDO = outline_color.rgb;
	ALPHA = outline_color.a * pulse;
}
