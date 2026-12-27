shader_type canvas_item;
uniform vec4 lacquer : source_color = vec4(1.0);

// Keep the cockpit, specular points, hull outline and player silhouette intact.
void fragment() {
	vec4 hull = COLOR;
	float light = dot(hull.rgb, vec3(0.25, 0.6, 0.15));
	float wings = step(0.174, abs(UV.x - 0.5)) * step(0.3, UV.y);
	vec3 finish = lacquer.rgb * (light * 1.26) + vec3(pow(light, 5.0) * 0.28);
	COLOR.rgb = mix(hull.rgb, finish, wings * 0.92);
}
