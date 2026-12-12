shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tete des avatars : une boule a la couleur du joueur, avec le visage (yeux, sourcils et
// bouche sur fond transparent, assets/emojis/faces) enroule sur l'avant (-Z).
//
// Projection azimutale (distance au centre de l'image = angle depuis l'avant de la boule)
// et non plus a plat : une projection plane ecrase tout pres de la silhouette.

// Le bord de chaque image est transparent : repeat_disable n'etire rien sur l'arriere.
uniform sampler2D emoji : source_color, filter_linear_mipmap, repeat_disable;
// Angle (degres, depuis l'avant de la boule) ou tombe le rayon face_radius de l'image.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
// Rayon du visage dans l'image OpenMoji (0.5 = bord de l'image).
uniform float face_radius = 0.335;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

instance uniform vec4 tint : source_color = vec4(1.0);

// Rien n'est dessine au-dessus de cette hauteur (repere global, metres) : Avatar.cut_above().
instance uniform float cut_above = 1000.0;

varying vec3 v_dir;
varying float v_height;

void vertex() {
	v_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	v_dir = normalize(VERTEX);
}

void fragment() {
	if (v_height > cut_above) {
		discard;
	}
	vec3 dir = normalize(v_dir);
	// Angle depuis l'avant (-Z) ; theta / sin(theta) evite la division par zero au centre.
	float theta = acos(clamp(-dir.z, -1.0, 1.0));
	float side = length(dir.xy);
	float stretch = side > 0.0001 ? theta / side : 1.0;
	// Vu de face (camera en -Z regardant vers +Z), la droite de l'image est en -X.
	vec2 offset = -dir.xy * stretch * face_radius / radians(face_angle);
	vec4 face = texture(emoji, vec2(0.5) + offset);
	ALBEDO = mix(tint.rgb, face.rgb, face.a);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
