shader_type spatial;
// El aro de un SearchSpot: hasta dónde se puede orbitar, llenándose a medida que se lo revisa.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(0.9, 0.67, 0.36);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 0.0;
// Grosor, como fracción del radio
uniform float width = 0.035;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float pixel = fwidth(r);
	float band = smoothstep(1.0 - width - pixel, 1.0 - width, r) * (1.0 - smoothstep(1.0 - pixel, 1.0, r));
	float turn = atan(p.x, -p.y) / TAU;
	turn = turn < 0.0 ? turn + 1.0 : turn;
	float filled = step(turn, progress);
	ALBEDO = color;
	ALPHA = band * alpha * mix(0.2, 0.95, filled);
}
