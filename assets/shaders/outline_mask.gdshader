shader_type spatial;
render_mode unshaded, depth_test_disabled, shadows_disabled;
stencil_mode write, compare_always, 1;

// Draws nothing: marks in the stencil buffer where the object is, so that
// outline_silhouette.gdshader only draws around it.
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
