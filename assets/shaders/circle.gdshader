shader_type canvas_item;
// Decoupe un ColorRect ou une TextureRect carree en disque (pastilles de couleur).

void fragment() {
	float distance_to_center = length(UV - vec2(0.5));
	float edge = fwidth(distance_to_center);
	COLOR.a *= 1.0 - smoothstep(0.5 - edge * 1.5, 0.5, distance_to_center);
}
