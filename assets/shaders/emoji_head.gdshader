shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tete des avatars : une boule a la couleur du joueur, avec l'emoji enroule sur l'avant
// (-Z). Dans l'emoji, la couleur de fond du visage (skin) est remplacee par la couleur du
// joueur (tint), le reste garde ses couleurs.
//
// Projection azimutale (distance au centre de l'image = angle depuis l'avant de la boule)
// et non plus a plat : une projection plane ecrase tout pres de la silhouette, ce qui
// obligeait a couper l'image au bord du visage. Les cornes, cheveux de clown, glacons et
// etoiles qui debordent du cercle (jusqu'a 0.48 du bord de l'image) etaient alors tranches
// net.
//
// Le trait noir du cercle du visage OpenMoji, lui, n'est pas dessine : sur la boule il
// faisait un liseret autour de la tete (retour client). Seul ce cercle est efface, pas les
// traits des elements qui le traversent ou s'y accrochent (etoiles, glacons, cornes) :
// voir ring_mask.

uniform sampler2D emoji : source_color, filter_linear_mipmap, repeat_disable;
// Couleur de fond du visage dans l'image (Emojis.skin), a remplacer par tint.
uniform vec4 skin : source_color = vec4(1.0);
// Angle (degres, depuis l'avant de la boule) ou tombe le bord exterieur du cercle du visage.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
// Bord exterieur du trait noir du cercle du visage dans l'image OpenMoji (0.5 = bord de
// l'image). Le trait va de 0.306 a 0.333 (mesure sur les PNG 618 px).
uniform float face_radius = 0.335;
// Bande effacee autour de ce trait : un peu plus large que lui, pour que son flou de
// mipmap (tete vue de loin) disparaisse aussi. Le bord interieur reste au-dela des
// lunettes (cool : 0.29) et des sourcils.
uniform float ring_inner = 0.294;
uniform float ring_outer = 0.35;
// Rayon ou l'on verifie que le fond du visage borde le trait (entre le trait et les
// elements du visage les plus excentres).
uniform float ring_probe = 0.299;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

instance uniform vec4 tint : source_color = vec4(1.0);

varying vec3 v_dir;

void vertex() {
	v_dir = normalize(VERTEX);
}

// Part de `c` sur la droite noir-peau : 1 sur le fond du visage, sur un trait noir et sur
// leurs bords lisses, 0 sur une autre couleur (blanc des yeux, langue, cornes...).
float on_skin_line(vec3 c, out float t) {
	t = clamp(dot(c, skin.rgb) / max(dot(skin.rgb, skin.rgb), 0.001), 0.0, 1.0);
	return smoothstep(0.12, 0.04, length(c - skin.rgb * t));
}

// 1 la ou le pixel appartient au trait du cercle du visage : dans la bande autour du
// cercle, noir, peau ou transparent, et borde cote interieur par le fond du visage. Un
// element qui traverse le cercle (etoile, glacon) cache ce fond a cet angle : son trait
// est garde. La sonde est lue sans mipmap, sinon de loin le flou du trait la noircit.
float ring_mask(vec2 uv, vec4 face) {
	vec2 from_center = uv - vec2(0.5);
	float r = length(from_center);
	float band = smoothstep(ring_inner - 0.004, ring_inner, r) * smoothstep(ring_outer + 0.006, ring_outer, r);
	vec4 probe = textureLod(emoji, vec2(0.5) + from_center / max(r, 0.0001) * ring_probe, 0.0);
	float probe_t;
	float probe_skin = probe.a * on_skin_line(probe.rgb, probe_t) * smoothstep(0.6, 0.85, probe_t);
	float face_t;
	float dark_or_clear = max(on_skin_line(face.rgb, face_t), 1.0 - face.a);
	return band * probe_skin * dark_or_clear;
}

void fragment() {
	vec3 dir = normalize(v_dir);
	// Angle depuis l'avant (-Z) ; theta / sin(theta) evite la division par zero au centre.
	float theta = acos(clamp(-dir.z, -1.0, 1.0));
	float side = length(dir.xy);
	float stretch = side > 0.0001 ? theta / side : 1.0;
	// Vu de face (camera en -Z regardant vers +Z), la droite de l'image est en -X.
	vec2 offset = -dir.xy * stretch * face_radius / radians(face_angle);
	vec2 uv = vec2(0.5) + offset;
	vec4 face = texture(emoji, uv);
	// Hors de l'image : rien (le bord serait etire par repeat_disable).
	vec2 inside_uv = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	float shown = face.a * inside_uv.x * inside_uv.y;
	// Part de peau dans le pixel (t) : 1 sur le fond, 0 sur un trait noir, entre les deux
	// sur les bords lisses. Un pixel hors de la droite peau-noir n'est pas recolore.
	float t;
	float line = on_skin_line(face.rgb, t);
	float on_skin = t * line;
	vec3 recolored = face.rgb + (tint.rgb - skin.rgb) * on_skin;
	vec3 albedo = mix(tint.rgb, clamp(recolored, 0.0, 1.0), shown);
	ALBEDO = mix(albedo, tint.rgb, ring_mask(uv, face) * inside_uv.x * inside_uv.y);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
