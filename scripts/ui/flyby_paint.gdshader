shader_type canvas_item;
uniform vec4 lacquer : source_color = vec4(1.0);
uniform bool exhaust = false;

void fragment() {
	vec3 hull = COLOR.rgb;
	if (exhaust) {
		// The blue engine texture stores its hottest filaments in the red channel.
		COLOR.rgb = mix(lacquer.rgb, vec3(1.0), smoothstep(0.15, 1.0, hull.r));
	} else {
		// Panel boundaries in the 352 × 232 three-quarter view in make_launch_art.py.
		vec2 p = UV * vec2(352.0, 232.0);
		bool far_wing = p.x < 177.0 && p.y < 89.0;
		bool near_wing = p.y > 177.0 - 0.34 * p.x && (p.x > 168.0 || p.y > 158.0);
		if (far_wing || near_wing) {
			float shade = dot(hull, vec3(0.25, 0.60, 0.15));
			float band = smoothstep(0.04, 0.30, hull.r - hull.b);
			vec3 panel = mix(hull, lacquer.rgb, 0.74 * smoothstep(0.15, 0.90, shade));
			COLOR.rgb = mix(panel, lacquer.rgb * (0.28 + hull.r * 0.8), band);
		}
	}
}
