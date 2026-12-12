shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tetes des spectateurs Twitch (ChatterCrowd) : comme emoji_head.gdshader, mais pour un
// MultiMesh. Tous les visages sont dans un atlas ; chaque instance donne sa case dans
// INSTANCE_CUSTOM.x et sa couleur dans COLOR.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 3.0);
// Meme projection azimutale que emoji_head.gdshader.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
uniform float face_radius = 0.335;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_dir;
varying float v_cell;

void vertex() {
	v_dir = normalize(VERTEX);
	v_cell = INSTANCE_CUSTOM.x;
}

void fragment() {
	// Case arrondie : interpolee, 4.0 peut arriver en 3.9999 et sauter d'une case a l'autre.
	float index = floor(v_cell + 0.5);
	vec2 cell = vec2(index - grid.x * floor(index / grid.x + 0.001), floor(index / grid.x + 0.001));
	vec3 dir = normalize(v_dir);
	float theta = acos(clamp(-dir.z, -1.0, 1.0));
	float side = length(dir.xy);
	float stretch = side > 0.0001 ? theta / side : 1.0;
	vec2 offset = -dir.xy * stretch * face_radius / radians(face_angle);
	// Borne a la case : au-dela on lirait le visage voisin (les bords de case sont transparents).
	vec4 face = texture(atlas, (cell + clamp(vec2(0.5) + offset, 0.0, 1.0)) / grid);
	ALBEDO = mix(COLOR.rgb, face.rgb, face.a);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
