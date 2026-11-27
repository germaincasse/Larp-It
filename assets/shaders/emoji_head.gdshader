shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tete des avatars : une boule a la couleur du joueur, avec l'emoji projete a plat sur
// l'avant seulement (-Z). Le cercle du visage OpenMoji et son contour noir ne sont pas
// dessines : les traits (yeux, bouche...) flottent sur la boule. Rien ne s'etire sur
// les cotes ni ne revient par derriere. Dans l'emoji, la couleur de fond du visage
// (skin) est remplacee par la couleur du joueur (tint), le reste garde ses couleurs.

uniform sampler2D emoji : source_color, filter_linear_mipmap, repeat_disable;
// Couleur de fond du visage dans l'image (Emojis.skin), a remplacer par tint.
uniform vec4 skin : source_color = vec4(1.0);
// Rayon de la boule couvert par le visage, vu de face (1 = jusqu'a la silhouette).
uniform float face_size : hint_range(0.3, 1.0) = 0.8;
// Rayon du cercle du visage dans l'image OpenMoji (0.5 = bord de l'image), juste avant
// son contour noir : tout ce qui est au-dela n'est pas dessine.
uniform float face_radius = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

instance uniform vec4 tint : source_color = vec4(1.0);

varying vec3 v_dir;

void vertex() {
	v_dir = normalize(VERTEX);
}

void fragment() {
	// Vu de face (camera en -Z regardant vers +Z), la droite de l'image est en -X.
	vec2 offset = -v_dir.xy * face_radius / face_size;
	vec4 face = texture(emoji, vec2(0.5) + offset);
	// Part de peau dans le pixel : 1 sur le fond, 0 sur un trait noir, entre les deux
	// sur les bords lisses. Un pixel hors de la droite peau-noir (blanc des yeux,
	// langue...) n'est pas recolore.
	float t = clamp(dot(face.rgb, skin.rgb) / max(dot(skin.rgb, skin.rgb), 0.001), 0.0, 1.0);
	float on_skin = t * smoothstep(0.12, 0.04, length(face.rgb - skin.rgb * t));
	vec3 recolored = face.rgb + (tint.rgb - skin.rgb) * on_skin;
	float inside = smoothstep(face_radius, face_radius - 0.012, length(offset));
	float front = step(v_dir.z, 0.0);
	ALBEDO = mix(tint.rgb, clamp(recolored, 0.0, 1.0), face.a * inside * front);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
