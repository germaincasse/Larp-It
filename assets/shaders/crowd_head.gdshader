shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Tetes des spectateurs Twitch (ChatterCrowd) : comme emoji_head.gdshader, mais pour un
// MultiMesh. Tous les emojis sont dans un atlas ; chaque instance donne sa case et la
// couleur de peau de son emoji dans INSTANCE_CUSTOM (x = case, yzw = skin), sa couleur dans COLOR.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 3.0);
// Meme projection azimutale que emoji_head.gdshader : l'emoji entier, contour compris.
uniform float face_angle : hint_range(30.0, 70.0) = 48.0;
uniform float face_radius = 0.335;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_dir;
varying vec4 v_custom;

void vertex() {
	v_dir = normalize(VERTEX);
	v_custom = INSTANCE_CUSTOM;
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
	float t = clamp(dot(face.rgb, skin) / max(dot(skin, skin), 0.001), 0.0, 1.0);
	float on_skin = t * smoothstep(0.12, 0.04, length(face.rgb - skin * t));
	vec3 recolored = face.rgb + (tint - skin) * on_skin;
	ALBEDO = mix(tint, clamp(recolored, 0.0, 1.0), face.a * inside_uv.x * inside_uv.y);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
