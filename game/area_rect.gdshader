shader_type spatial;
// El borde de un AreaRect: una cortina de rayas en diagonal que aparece cerca del jugador.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 line_color : source_color = vec3(0.9, 0.67, 0.36);
// Entero en el editor y cuando el área lo pide (una PlayZone, mientras el jugador está afuera)
uniform bool always_visible = false;
uniform vec3 player_position;
// A qué distancia del jugador empieza a verse y a cuál se ve del todo (m)
uniform float fade_from = 9.0;
uniform float fade_to = 3.0;
// Entre raya y raya (m), y qué parte ocupa cada una
uniform float stripe_size = 0.8;
uniform float stripe_width = 0.3;
uniform float max_alpha = 0.55;
// Con la cortina entera a la vista, cuánto sube desde el pie del jugador (m)
uniform float alarm_height = 12.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV: metros a lo largo del borde y de alto
	float s = (UV.x + UV.y) / stripe_size;
	float pixel = max(fwidth(s), 0.0001);
	float stripe = abs(fract(s) - 0.5) * 2.0;
	float lines = smoothstep(1.0 - stripe_width - pixel, 1.0 - stripe_width + pixel, stripe);
	// De lejos, las rayas más finas que un píxel titilarían: se llevan a su promedio
	lines = mix(lines, stripe_width, smoothstep(0.3, 0.8, pixel));

	float near = 1.0 - smoothstep(fade_to, fade_from, distance(world_position, player_position));
	float whole = 1.0 - smoothstep(0.0, alarm_height, abs(world_position.y - player_position.y));
	float shown = always_visible ? max(whole, near) : near;
	ALBEDO = line_color;
	ALPHA = (0.12 + 0.88 * lines) * shown * max_alpha;
}
