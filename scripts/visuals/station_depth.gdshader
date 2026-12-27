shader_type canvas_item;
render_mode unshaded;

// The vertex holds deck coordinates. UV.x is height above the deck.
uniform vec3 flight;
uniform float side;

void vertex() {
	float y = flight.y + VERTEX.y;
	float x = side * (flight.x * 0.815 - VERTEX.x) - flight.z * 46.0;
	float zoom = 1480.0 / max(1480.0 - y * 0.53 - UV.x * 0.85, 360.0);
	VERTEX = vec2(x, y * 0.64 - UV.x * 0.69) * zoom;
}
