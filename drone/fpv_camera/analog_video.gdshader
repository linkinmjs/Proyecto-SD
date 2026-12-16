shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The picture as it arrives over an analog video link: soft, with colors that smear, light
// grain and, as the signal drops, streaks, torn lines, no color and finally snow.
// AnalogVideo writes the uniforms every frame.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// How much of the signal is lost, for the whole picture
uniform float loss : hint_range(0.0, 1.0) = 0.0;
// Interference burst: strength, center (0 top, 1 bottom) and half height of the band it hits
uniform float burst : hint_range(0.0, 1.0) = 0.0;
uniform float burst_center = 0.5;
uniform float burst_size = 0.2;
// Number of the video field: the noise changes with it, not with the game's frame rate
uniform int field = 0;

const float LINES = 480.0;
const float COLUMNS = 720.0;


// PCG hash: three independent values in 0..1 per cell, without the patterns of sin()
vec3 rand(float x, float y, int salt) {
	uvec3 v = uvec3(uint(int(x) + 4096), uint(int(y) + 4096), uint(field * 16 + salt));
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> uvec3(16u);
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return vec3(v >> uvec3(8u)) / 16777216.0;
}

vec3 rgb_to_yiq(vec3 c) {
	return vec3(
			dot(c, vec3(0.299, 0.587, 0.114)),
			dot(c, vec3(0.596, -0.274, -0.322)),
			dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq_to_rgb(vec3 c) {
	return vec3(
			dot(c, vec3(1.0, 0.956, 0.621)),
			dot(c, vec3(1.0, -0.272, -0.647)),
			dot(c, vec3(1.0, -1.106, 1.703)));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float line = floor(uv.y * LINES);
	float column = floor(uv.x * COLUMNS);

	// A burst only hits its band; the loss is everywhere
	float band = burst * (1.0 - smoothstep(0.0, burst_size, abs(uv.y - burst_center)));
	float noise = clamp(loss + band, 0.0, 1.0);

	// Sync: every line starts a bit off, and groups of lines slip together
	vec3 line_rand = rand(line, 0.0, 1);
	uv.x += (line_rand.x - 0.5) * mix(0.0004, 0.014, noise * noise);
	vec3 group_rand = rand(floor(uv.y * LINES / 18.0), 0.0, 2);
	float torn = step(1.0 - 0.3 * noise * noise, group_rand.x);
	uv.x += torn * (group_rand.y - 0.5) * 0.2 * noise;
	// Almost without signal the picture also loses the vertical sync and jumps
	vec3 field_rand = rand(0.0, 0.0, 3);
	float jump = step(1.0 - 0.2 * smoothstep(0.65, 1.0, loss), field_rand.x);
	uv.y = fract(uv.y + jump * (field_rand.y - 0.5) * 0.3);

	// Brightness keeps some detail; color has much less bandwidth, so it smears to the right
	float dx = 1.0 / COLUMNS;
	vec3 center = texture(screen_texture, uv).rgb;
	vec3 sides = texture(screen_texture, uv - vec2(dx * 0.8, 0.0)).rgb
			+ texture(screen_texture, uv + vec2(dx * 0.8, 0.0)).rgb;
	float luma = rgb_to_yiq(center * 0.6 + sides * 0.2).x;
	vec3 smear = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		smear += texture(screen_texture, uv - vec2(dx * (float(i) * 1.6 - 0.8), 0.0)).rgb;
	}
	vec2 chroma = rgb_to_yiq(smear / 5.0).yz * 0.92;

	// Streaks: a line breaks up at some point and recovers along the way
	vec3 streak_rand = rand(line, 1.0, 4);
	float along = (SCREEN_UV.x * 1.3 - streak_rand.x * 1.3) / (0.03 + 0.4 * streak_rand.y * (0.3 + noise));
	float streak = step(streak_rand.z, 0.0004 + 0.3 * noise * noise)
			* step(0.0, along) * max(1.0 - along, 0.0);
	luma = mix(luma, step(0.35, line_rand.z), streak * 0.85);

	// Grain on top of the picture, and snow in place of it
	vec3 grain = rand(column, line, 5);
	luma += (grain.x - 0.5) * mix(0.05, 0.45, noise);
	luma = mix(luma, grain.y * 0.85, 0.88 * smoothstep(0.3, 1.0, noise));

	// Color noise comes in blotches; the color itself is the first thing to go
	// (smooth along the line and shifted on each one, so the cells never show up as a grid)
	float cell = SCREEN_UV.x * 50.0 + line_rand.y * 50.0;
	vec3 blotch = mix(rand(floor(cell), line, 6), rand(floor(cell) + 1.0, line, 6),
			smoothstep(0.0, 1.0, fract(cell)));
	chroma += (blotch.xy - 0.5) * 0.34 * noise;
	chroma *= 1.0 - smoothstep(0.4, 0.85, noise);

	// Scan lines, and blacks that are never fully black
	luma *= 0.97 + 0.03 * cos(SCREEN_UV.y * LINES * PI);
	luma = 0.025 + luma * 0.965;

	COLOR = vec4(clamp(yiq_to_rgb(vec3(luma, chroma)), 0.0, 1.0), 1.0);
}
