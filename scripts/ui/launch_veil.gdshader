shader_type canvas_item;
render_mode unshaded;

uniform vec4 night : source_color;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Match the engine's aspect-fit placement, including the tablet margins.
	float ratio = (SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x) * (TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y);
	vec2 fit = max(vec2(1.0), vec2(ratio, 1.0 / ratio));
	vec2 uv = (UV - 0.5) * fit / (1.0 + 0.06 * progress * progress) + 0.5;
	vec3 art = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		art = night.rgb;
	}

	// Reveal the ship before the menu so the two wordmarks never overlap.
	float t = smoothstep(0.34, 1.0, progress);
	float latitude = UV.y - 0.38;
	float limb = mix(1.22, -0.32, t) - UV.x - 0.42 * latitude * latitude;
	float rim = exp(-abs(limb) * 64.0);
	float core = 1.0 - smoothstep(0.0, 0.002, abs(limb));
	art *= smoothstep(-0.04, 0.12, limb);
	art += (rim * vec3(1.0, 0.33, 0.07) + core * vec3(0.9, 0.86, 0.58)) * (1.0 - abs(latitude));
	COLOR = vec4(art, smoothstep(-0.12, 0.012, limb));
}
