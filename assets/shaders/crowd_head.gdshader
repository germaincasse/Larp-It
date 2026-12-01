shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tetes des spectateurs Twitch (ChatterCrowd) : comme emoji_head.gdshader, mais pour un
// MultiMesh. Tous les emojis sont dans un atlas ; chaque instance donne sa case et la
// couleur de peau de son emoji dans INSTANCE_CUSTOM (x = case, yzw = skin), sa couleur dans COLOR.
// Le trait noir du cercle du visage n'est pas dessine (retour client, comme sur les joueurs) :
// meme effacement que emoji_head.gdshader (ring_mask), lu dans la case de l'atlas.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 3.0);
// Meme projection azimutale que emoji_head.gdshader : l'emoji entier, contour compris.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
uniform float face_radius = 0.335;
// Bande effacee autour du trait du cercle, et rayon de la sonde : voir emoji_head.gdshader.
// Sonde un peu plus au centre et tolerance plus large que sur les joueurs : les cases de
// l'atlas font 256 px (reduites au Lanczos), le trait y bave et frange un peu.
uniform float ring_inner = 0.294;
uniform float ring_outer = 0.35;
uniform float ring_probe = 0.285;
uniform float ring_tolerance = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_dir;
varying vec4 v_custom;

void vertex() {
	v_dir = normalize(VERTEX);
	v_custom = INSTANCE_CUSTOM;
}

// Part de `c` sur la droite noir-peau (voir emoji_head.gdshader).
float on_skin_line(vec3 c, vec3 skin, out float t, float tolerance) {
	t = clamp(dot(c, skin) / max(dot(skin, skin), 0.001), 0.0, 1.0);
	return smoothstep(tolerance, tolerance * 0.33, length(c - skin * t));
}

// 1 sur le trait du cercle du visage (voir emoji_head.gdshader), lu dans la case `cell`.
float ring_mask(vec2 uv, vec4 face, vec3 skin, vec2 cell) {
	vec2 from_center = uv - vec2(0.5);
	float r = length(from_center);
	float band = smoothstep(ring_inner - 0.004, ring_inner, r) * smoothstep(ring_outer + 0.006, ring_outer, r);
	vec2 probe_uv = vec2(0.5) + from_center / max(r, 0.0001) * ring_probe;
	vec4 probe = textureLod(atlas, (cell + probe_uv) / grid, 0.0);
	float probe_t;
	float probe_skin = probe.a * on_skin_line(probe.rgb, skin, probe_t, 0.12) * smoothstep(0.6, 0.85, probe_t);
	float face_t;
	float dark_or_clear = max(on_skin_line(face.rgb, skin, face_t, ring_tolerance), 1.0 - face.a);
	return band * probe_skin * dark_or_clear;
}

void fragment() {
	vec3 tint = COLOR.rgb;
	vec3 skin = v_custom.yzw;
	// Case arrondie : interpolee, 4.0 peut arriver en 3.9999 et sauter d'une case a l'autre.
	float index = floor(v_custom.x + 0.5);
	vec2 cell = vec2(index - grid.x * floor(index / grid.x + 0.001), floor(index / grid.x + 0.001));
	vec3 dir = normalize(v_dir);
	float theta = acos(clamp(-dir.z, -1.0, 1.0));
	float side = length(dir.xy);
	float stretch = side > 0.0001 ? theta / side : 1.0;
	vec2 offset = -dir.xy * stretch * face_radius / radians(face_angle);
	vec2 uv = vec2(0.5) + offset;
	vec4 face = texture(atlas, (cell + clamp(uv, 0.0, 1.0)) / grid);
	// Hors de la case : rien (on lirait l'emoji voisin dans l'atlas).
	vec2 inside_uv = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	float t;
	float on_skin = on_skin_line(face.rgb, skin, t, 0.12) * t;
	vec3 recolored = face.rgb + (tint - skin) * on_skin;
	vec3 albedo = mix(tint, clamp(recolored, 0.0, 1.0), face.a * inside_uv.x * inside_uv.y);
	ALBEDO = mix(albedo, tint, ring_mask(uv, face, skin, cell) * inside_uv.x * inside_uv.y);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
