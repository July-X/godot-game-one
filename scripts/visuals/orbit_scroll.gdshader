shader_type canvas_item;
render_mode unshaded;

uniform sampler2D drift : source_color, filter_linear, repeat_enable;
uniform vec2 scroll_px;
uniform bool rift;
varying float layer_alpha;

void vertex() {
	// The atlas contains transparent space. Fade the composite, including that sky.
	layer_alpha = COLOR.a;
}

void fragment() {
	// Both strips share the same design width. Only the vertical field of view changes.
	float width = 1.0 / TEXTURE_PIXEL_SIZE.x;
	float y = 225.0 + (UV.y - 0.5) * width * SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y;
	float x = clamp(UV.x, 0.5 * TEXTURE_PIXEL_SIZE.x, 1.0 - 0.5 * TEXTURE_PIXEL_SIZE.x);
	vec3 sky = texture(drift, vec2(x, (y - scroll_px.x) / float(textureSize(drift, 0).y))).rgb;
	vec4 planet = texture(TEXTURE, vec2(x, (y - scroll_px.y) * TEXTURE_PIXEL_SIZE.y));
	if (rift) {
		sky = sky.bgr * vec3(0.77, 0.57, 1.10) + vec3(0.0, 0.008, 0.055);
	}
	COLOR = vec4(mix(sky, planet.rgb, planet.a), layer_alpha);
}
