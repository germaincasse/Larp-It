// Chaussee de la ville vue des baies (res://scenes/world/city_view.gd) : asphalte, ligne
// centrale en tirets et passages pietons, d'apres le quadrillage des rues (memes valeurs
// que le script). Les ilots (trottoirs) sont des volumes poses par-dessus.
shader_type spatial;

uniform float pitch = 56.0;
uniform float street = 16.0;
uniform vec2 origin = vec2(18.2, 20.0);
uniform vec4 asphalt : source_color = vec4(0.2, 0.2, 0.22, 1.0);
uniform vec4 paint : source_color = vec4(0.88, 0.88, 0.82, 1.0);

varying vec2 q;

void vertex() {
	q = VERTEX.xz - origin;
}

void fragment() {
	// Distance a l'axe de rue le plus proche : d.x pour les rues orientees Z, d.y pour celles orientees X
	vec2 d = abs(mod(q + pitch * 0.5, pitch) - pitch * 0.5);
	float half_s = street * 0.5;
	vec2 dash = step(0.5, fract(q / 6.0));
	float center_x = step(half_s + 4.0, d.x) * step(d.y, 0.12) * dash.x;
	float center_z = step(half_s + 4.0, d.y) * step(d.x, 0.12) * dash.y;
	float zebra_x = step(half_s + 0.5, d.x) * step(d.x, half_s + 3.5) * step(d.y, half_s - 0.8) * step(fract(q.y / 1.2), 0.5);
	float zebra_z = step(half_s + 0.5, d.y) * step(d.y, half_s + 3.5) * step(d.x, half_s - 0.8) * step(fract(q.x / 1.2), 0.5);
	float m = max(max(center_x, center_z), max(zebra_x, zebra_z));
	// Marquage plus fin qu'un pixel : on l'efface (sinon il fourmille au loin)
	vec2 fw = fwidth(q);
	m *= 1.0 - clamp(max(fw.x, fw.y) * 4.0 - 1.0, 0.0, 1.0);
	ALBEDO = mix(asphalt.rgb, paint.rgb, m);
	ROUGHNESS = 0.95;
}
