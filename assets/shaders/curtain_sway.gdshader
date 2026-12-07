shader_type spatial;
// Rideaux de la salle des exposes qui ondulent doucement (retour du test du 2026-12-06 :
// le decor paraissait fige). Meme rendu que leur materiau d'origine (couleur unie ou
// couleurs de sommets, mat), plus un balancement : nul en haut (la tringle), plus fort en
// bas. Le deplacement suit l'axe horizontal du tissu, le meme pour ses deux faces.

render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
// Hauteurs (repere du maillage) de la tringle et du bas du rideau.
uniform float top_y = 13.0;
uniform float bottom_y = 1.0;
// Amplitude en bas (metres), vitesse (radians par seconde), nombre d'ondes par metre.
uniform float amplitude = 0.05;
uniform float speed = 0.9;
uniform float waves_per_meter = 0.35;

void vertex() {
	vec3 axis = abs(NORMAL.x) > abs(NORMAL.z) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	float along = axis.x > 0.5 ? VERTEX.z : VERTEX.x;
	float hang = clamp((top_y - VERTEX.y) / max(top_y - bottom_y, 0.01), 0.0, 1.0);
	float k = waves_per_meter * 6.2831853;
	float wave = sin(TIME * speed + along * k) + 0.5 * sin(TIME * speed * 1.7 + along * k * 2.3 + 1.3);
	VERTEX += axis * amplitude * hang * hang * wave;
}

void fragment() {
	vec3 color = albedo.rgb;
	if (use_vertex_color) {
		color *= COLOR.rgb;
	}
	ALBEDO = color;
	ROUGHNESS = roughness;
}
