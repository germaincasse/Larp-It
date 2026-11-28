// Voitures de la ville vue des baies (res://scenes/world/city_view.gd) : chaque instance
// roule le long de son +X local, en boucle sur sa voie, sans aucun calcul cote CPU.
// INSTANCE_CUSTOM : r = vitesse (m/s), g = longueur de la voie, b = phase (m).
shader_type spatial;

varying vec3 lp;
varying vec3 n;

void vertex() {
	lp = VERTEX;
	n = NORMAL;
	VERTEX.x += mod(INSTANCE_CUSTOM.b + TIME * INSTANCE_CUSTOM.r, INSTANCE_CUSTOM.g) - INSTANCE_CUSTOM.g * 0.5;
}

void fragment() {
	// Pavillon vitre au milieu du toit
	float cabin = step(0.5, n.y) * step(abs(lp.x), 1.0);
	ALBEDO = mix(COLOR.rgb, vec3(0.05, 0.06, 0.08), cabin);
	ROUGHNESS = mix(0.35, 0.1, cabin);
	METALLIC = 0.3;
}
