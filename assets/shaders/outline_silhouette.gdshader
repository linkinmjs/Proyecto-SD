shader_type spatial;
render_mode unshaded, cull_front;
// Only outside what outline_mask.gdshader marked: around the whole object, not each mesh
stencil_mode read, compare_not_equal, 1;

#include "res://assets/shaders/outline.gdshaderinc"
